#!/usr/bin/env python3
"""Resolve an exact vCenter network display name to its Managed Object ID.

Terraform's external data source sends network_name, datacenter_name and the
non-secret effective allow_unverified_ssl policy on stdin.
The resolver discovers the Datacenter identifier from the Datacenter's logical name,
then lists networks in that Datacenter and compares names locally.

vSphere escapes reserved characters in inventory names. In particular, "/" is
returned as "%2f" and "\" as "%5c"; literal percent signs are escaped as "%25".
These names are decoded before exact matching so consumers can use the normal
human-readable display name in their Terraform configuration.

Credentials and the vCenter address are read from TF_VAR_* environment variables.
They are never passed in the external data-source query or returned to Terraform.
"""
from __future__ import annotations

import base64
import json
import os
import ssl
import sys
import unicodedata
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import unquote, urlencode
from urllib.request import Request, urlopen

TIMEOUT_SECONDS = 30

TYPE_MAP = {
    "STANDARD_PORTGROUP": "Network",
    "DISTRIBUTED_PORTGROUP": "DistributedVirtualPortgroup",
    "OPAQUE_NETWORK": "OpaqueNetwork",
    "Network": "Network",
    "DistributedVirtualPortgroup": "DistributedVirtualPortgroup",
    "OpaqueNetwork": "OpaqueNetwork",
}


class ResolverError(Exception):
    """Safe, user-facing network discovery error."""


def normalize_server(value: str) -> str:
    server = value.strip().rstrip("/")
    if server.startswith("https://"):
        server = server[len("https://"):]
    elif server.startswith("http://"):
        raise ResolverError(
            "The vCenter network resolver requires HTTPS; HTTP is not supported."
        )
    if not server or "/" in server:
        raise ResolverError(
            "TF_VAR_vsphere_server must be a vCenter hostname or IP, optionally with a port; "
            "do not include a URL path."
        )
    return f"https://{server}"


def decode_json(payload: bytes) -> Any:
    try:
        return json.loads(payload.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ResolverError(
            "vCenter returned a non-JSON response from the inventory API."
        ) from exc


def extract_session_id(payload: Any) -> str:
    if isinstance(payload, str):
        return payload
    if isinstance(payload, dict):
        value = payload.get("value") or payload.get("session_id")
        if isinstance(value, str):
            return value
    raise ResolverError(
        "vCenter authenticated but did not return a recognizable API session identifier."
    )


def extract_list(payload: Any, resource_name: str) -> list[dict[str, Any]]:
    if isinstance(payload, list):
        values = payload
    elif isinstance(payload, dict) and isinstance(payload.get("value"), list):
        values = payload["value"]
    else:
        raise ResolverError(
            f"vCenter returned an unexpected {resource_name} list response structure."
        )
    return [item for item in values if isinstance(item, dict)]


def decode_inventory_name(value: str) -> str:
    """Decode VMware's escaped inventory-name representation exactly once."""
    try:
        decoded = unquote(value, encoding="utf-8", errors="strict")
    except UnicodeDecodeError as exc:
        raise ResolverError(
            "vCenter returned an inventory name with invalid percent-encoded UTF-8."
        ) from exc
    return unicodedata.normalize("NFC", decoded)


def canonical_name(value: str) -> str:
    """Normalize Unicode composition without changing case or whitespace."""
    return unicodedata.normalize("NFC", value)


def extract_datacenter_id(item: dict[str, Any]) -> str | None:
    # The vCenter Automation API uses "datacenter"; "id" is accepted defensively
    # for compatible wrappers, but the official response field takes precedence.
    value = item.get("datacenter") or item.get("id")
    return value if isinstance(value, str) and value.strip() else None


def matching_datacenters(
    datacenters: list[dict[str, Any]], requested_name: str
) -> list[dict[str, Any]]:
    requested = canonical_name(requested_name)
    return [
        item
        for item in datacenters
        if isinstance(item.get("name"), str)
        and decode_inventory_name(item["name"]) == requested
    ]


def select_datacenter_id(
    datacenters: list[dict[str, Any]], requested_name: str
) -> str:
    matches = matching_datacenters(datacenters, requested_name)

    # A duplicate display name is not safe to resolve by guessing.
    unique: dict[str, dict[str, Any]] = {}
    for item in matches:
        identifier = extract_datacenter_id(item)
        if identifier:
            unique[identifier] = item

    if not unique:
        raise ResolverError(
            f"No visible vCenter Datacenter named {requested_name!r} was found. "
            "Check the configured Datacenter name and the account's inventory permissions."
        )

    if len(unique) > 1:
        ids = ", ".join(sorted(unique))
        raise ResolverError(
            f"Datacenter name {requested_name!r} is ambiguous in vCenter "
            f"(matching identifiers: {ids}). A name-only lookup cannot safely choose one."
        )

    return next(iter(unique))


def extract_network_list(payload: Any) -> list[dict[str, Any]]:
    return extract_list(payload, "network")


def extract_datacenter_list(payload: Any) -> list[dict[str, Any]]:
    return extract_list(payload, "Datacenter")


def select_exact_network(
    networks: list[dict[str, Any]],
    requested_name: str,
    datacenter_name: str,
) -> dict[str, str]:
    requested = canonical_name(requested_name)

    # Compare after decoding VMware's escaped inventory name. Do not use substring
    # matching, case folding, or whitespace collapsing: those can select the wrong PG.
    matches = [
        item
        for item in networks
        if isinstance(item.get("name"), str)
        and decode_inventory_name(item["name"]) == requested
    ]

    # Collapse duplicate rows for the same network MOR, but never choose between
    # different network objects that happen to share a display name.
    unique: dict[str, dict[str, Any]] = {}
    for item in matches:
        network_id = item.get("network")
        if isinstance(network_id, str) and network_id.strip():
            unique[network_id] = item

    if not unique:
        raise ResolverError(
            f"No visible vCenter network named {requested_name!r} was found in "
            f"Datacenter {datacenter_name!r}. The resolver checked VMware-decoded "
            "inventory names. Check the exact display name and network visibility permissions."
        )

    if len(unique) > 1:
        candidates = ", ".join(
            f"{item.get('type', 'UNKNOWN')}:{network_id}"
            for network_id, item in sorted(unique.items())
        )
        raise ResolverError(
            f"Network name {requested_name!r} is ambiguous in Datacenter "
            f"{datacenter_name!r}. Matching objects: {candidates}. "
            "A name-only lookup cannot safely choose between multiple network objects."
        )

    network_id, item = next(iter(unique.items()))
    network_type = item.get("type")
    actual_name = item.get("name")

    if not isinstance(network_type, str) or not network_type.strip():
        raise ResolverError(
            f"vCenter returned network {requested_name!r} without a valid network type."
        )
    if not isinstance(actual_name, str):
        raise ResolverError(
            "vCenter returned a network entry without a display name."
        )

    return {
        "network_id": network_id,
        "network_name": decode_inventory_name(actual_name),
        "network_type": TYPE_MAP.get(network_type, network_type),
    }


def safe_http_error(exc: HTTPError, operation: str) -> ResolverError:
    status = exc.code
    if operation == "create session" and status == 401:
        return ResolverError(
            "vCenter rejected the runtime credentials (HTTP 401). "
            "Verify the username, password, and account status."
        )
    if status == 403 and operation.startswith("list"):
        return ResolverError(
            "The vCenter account authenticated but lacks permission to view the "
            f"required inventory objects during {operation} (HTTP 403)."
        )
    if status == 404:
        return ResolverError(
            f"The vCenter API endpoint for {operation} returned HTTP 404. "
            "Verify the vCenter version and API availability."
        )
    return ResolverError(
        f"The vCenter API failed during {operation} (HTTP {status})."
    )


def request_json(
    url: str,
    session_id: str,
    context: ssl.SSLContext,
    operation: str,
) -> Any:
    request = Request(
        url,
        headers={
            "vmware-api-session-id": session_id,
            "Accept": "application/json",
        },
        method="GET",
    )
    try:
        with urlopen(request, context=context, timeout=TIMEOUT_SECONDS) as response:
            return decode_json(response.read())
    except HTTPError as exc:
        raise safe_http_error(exc, operation) from None
    except URLError as exc:
        raise ResolverError(
            f"Could not connect to the vCenter API during {operation}: {exc.reason}"
        ) from None


def build_datacenter_list_url(base_url: str, datacenter_name: str) -> str:
    # Try the documented exact-name filter first. If vCenter's escaped-name
    # representation prevents a hit, list visible Datacenters and match locally.
    query = urlencode([("names", datacenter_name)])
    return f"{base_url}/api/vcenter/datacenter?{query}"


def build_network_list_url(base_url: str, datacenter_id: str) -> str:
    # Do not send the network name as an API filter: vCenter may return escaped
    # names such as "%2f" for a slash, so exact local comparison is authoritative.
    query = urlencode([("datacenters", datacenter_id)])
    return f"{base_url}/api/vcenter/network?{query}"


def list_datacenters(
    base_url: str,
    session_id: str,
    requested_name: str,
    context: ssl.SSLContext,
) -> list[dict[str, Any]]:
    filtered_payload = request_json(
        build_datacenter_list_url(base_url, requested_name),
        session_id,
        context,
        "list Datacenters by name",
    )
    filtered = extract_datacenter_list(filtered_payload)

    if matching_datacenters(filtered, requested_name):
        return filtered

    # Fallback is important for inventory names containing escaped characters.
    # The API caps this list at 1000 visible Datacenters.
    all_payload = request_json(
        f"{base_url}/api/vcenter/datacenter",
        session_id,
        context,
        "list Datacenters",
    )
    return extract_datacenter_list(all_payload)


def list_networks(
    base_url: str,
    session_id: str,
    datacenter_id: str,
    context: ssl.SSLContext,
) -> list[dict[str, Any]]:
    payload = request_json(
        build_network_list_url(base_url, datacenter_id),
        session_id,
        context,
        "list networks in selected Datacenter",
    )
    return extract_network_list(payload)


def create_session(
    base_url: str,
    username: str,
    password: str,
    context: ssl.SSLContext,
) -> str:
    token = base64.b64encode(
        f"{username}:{password}".encode("utf-8")
    ).decode("ascii")
    request = Request(
        f"{base_url}/api/session",
        data=b"",
        headers={
            "Authorization": f"Basic {token}",
            "Accept": "application/json",
        },
        method="POST",
    )
    try:
        with urlopen(request, context=context, timeout=TIMEOUT_SECONDS) as response:
            return extract_session_id(decode_json(response.read()))
    except HTTPError as exc:
        raise safe_http_error(exc, "create session") from None
    except URLError as exc:
        raise ResolverError(
            f"Could not connect to the vCenter API while creating a session: {exc.reason}"
        ) from None


def close_session(
    base_url: str,
    session_id: str,
    context: ssl.SSLContext,
) -> None:
    request = Request(
        f"{base_url}/api/session",
        headers={"vmware-api-session-id": session_id},
        method="DELETE",
    )
    try:
        with urlopen(request, context=context, timeout=TIMEOUT_SECONDS):
            pass
    except Exception:
        # Cleanup failure must not mask the primary resolution result/error.
        pass


def build_ssl_context(query: dict[str, Any]) -> ssl.SSLContext:
    """Use the effective Terraform TLS policy; fail closed on invalid input."""
    flag = query.get("allow_unverified_ssl", "false")
    if flag == "false":
        return ssl.create_default_context()
    if flag == "true":
        # Explicit opt-in only; HTTPS encryption without peer authentication
        # does not protect credentials against a man-in-the-middle.
        return _unverified_context()
    raise ResolverError(
        "allow_unverified_ssl must be the string 'true' or 'false'."
    )


def _unverified_context() -> ssl.SSLContext:
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    context.check_hostname = False
    context.verify_mode = ssl.CERT_NONE
    return context


def resolve(
    query: dict[str, Any],
    environ: dict[str, str] | None = None,
) -> dict[str, str]:
    env = os.environ if environ is None else environ
    network_name = query.get("network_name", "")
    datacenter_name = query.get("datacenter_name", "")
    username = env.get("TF_VAR_vsphere_user", "")
    password = env.get("TF_VAR_vsphere_password", "")
    server = env.get("TF_VAR_vsphere_server", "")

    if not isinstance(network_name, str) or not network_name.strip():
        raise ResolverError("The Terraform network_name query is empty.")
    if not isinstance(datacenter_name, str) or not datacenter_name.strip():
        raise ResolverError("The Terraform datacenter_name query is empty.")
    if not username or not password or not server:
        raise ResolverError(
            "Network auto-discovery requires TF_VAR_vsphere_user, "
            "TF_VAR_vsphere_password, and TF_VAR_vsphere_server to be present "
            "in the Terraform process environment."
        )

    base_url = normalize_server(server)
    # Default to verification; only the effective Terraform query flag can opt out.
    # Do not read a separate environment flag, which could conflict with tfvars.
    context = build_ssl_context(query)
    session_id = ""

    try:
        session_id = create_session(base_url, username, password, context)
        datacenters = list_datacenters(
            base_url, session_id, datacenter_name, context
        )
        datacenter_id = select_datacenter_id(datacenters, datacenter_name)
        networks = list_networks(
            base_url, session_id, datacenter_id, context
        )
        return select_exact_network(
            networks, network_name, datacenter_name
        )
    finally:
        if session_id:
            close_session(base_url, session_id, context)


def main() -> int:
    try:
        query = json.load(sys.stdin)
        if not isinstance(query, dict):
            raise ResolverError(
                "The external data-source query must be a JSON object."
            )
        result = resolve(query)
        # The external provider accepts only a JSON object containing string values.
        sys.stdout.write(json.dumps(result, separators=(",", ":")) + "\n")
        return 0
    except ResolverError as exc:
        sys.stderr.write(f"Network auto-discovery failed: {exc}\n")
        return 1
    except Exception as exc:  # defensive boundary for external-provider diagnostics
        sys.stderr.write(
            f"Network auto-discovery failed unexpectedly ({type(exc).__name__}).\n"
        )
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
