#!/usr/bin/env python3
"""Automate upstream AMD ROCm + Dakota junction tracking, version bumping, and pin validation."""

from __future__ import annotations

import argparse
import fnmatch
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

DAKOTA_REPO = "projectbluefin/dakota"
DAKOTA_JUNCTIONS = (
    "elements/freedesktop-sdk.bst",
    "elements/gnome-build-meta.bst",
)
DAKOTA_PLUGIN_FILES = (
    "elements/plugins/buildstream-plugins.bst",
    "elements/plugins/buildstream-plugins-community.bst",
)
DAKOTA_PATCH_QUEUES = (
    "patches/freedesktop-sdk-dakota",
    "patches/gnome-build-meta",
)
KEEP_PATCH_GLOBS = ("01[0-9][0-9]-*",)

RADEON_REPO = "https://repo.radeon.com"
LACT_REPO = "ilya-zlobintsev/LACT"
AMDGPU_TOP_REPO = "Umio-Yasuno/amdgpu_top"

SYSEXT_EL = "sysext/amd-rocm.bst"

_SHA256_RE = re.compile(r"^[0-9a-f]{64}$")

_GIT_SOURCE = re.compile(
    r"^(?P<indent>[ \t]*)- kind: (?:git_repo|git)[ \t]*\n"
    r"(?P<body>(?:(?P=indent)[ \t]+.*\n|[ \t]*\n)*)",
    re.MULTILINE,
)


def _github_headers() -> dict[str, str]:
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "dakota-amd-rocm-updater",
    }
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers


def _http_get_text(url: str, headers: dict[str, str] | None = None) -> str:
    req = urllib.request.Request(url, headers=headers or {"User-Agent": "dakota-amd-rocm-updater"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8")


def _github_get_json(path: str) -> dict:
    return json.loads(_http_get_text(f"https://api.github.com/{path}", _github_headers()))


def _validate_sha256(digest: str, label: str) -> str:
    val = digest.strip().lower().removeprefix("sha256:")
    if not _SHA256_RE.match(val):
        raise RuntimeError(f"{label}: invalid SHA-256 digest '{digest}'")
    return val


def _reject_symlinks(base: Path, rel: str) -> Path:
    path = base
    for part in Path(rel).parts:
        path = path / part
        if path.is_symlink():
            raise RuntimeError(
                f"{rel}: upstream has a symbolic link at {path.relative_to(base)}"
            )
    return path


def _source_fields(text: str, label: str) -> tuple[re.Match[str], dict[str, str]]:
    match = _GIT_SOURCE.search(text)
    if not match:
        raise RuntimeError(f"{label}: no git source found")
    fields: dict[str, str] = {}
    for line in match.group("body").splitlines():
        key, sep, value = line.strip().partition(":")
        if sep and key in ("ref", "track", "url"):
            fields[key] = value.strip()
    if "ref" not in fields:
        raise RuntimeError(f"{label}: git source has no ref")
    return match, fields


def _update_junction_refs(upstream_root: Path, rel: str) -> None:
    up_path = _reject_symlinks(upstream_root, rel)
    our_path = ROOT / rel
    if not up_path.is_file():
        raise RuntimeError(f"{rel}: missing in upstream checkout")
    if not our_path.is_file():
        raise RuntimeError(f"{rel}: missing locally")

    up_text = up_path.read_text(encoding="utf-8")
    our_text = our_path.read_text(encoding="utf-8")
    _, up_fields = _source_fields(up_text, f"upstream {rel}")
    match, our_fields = _source_fields(our_text, rel)

    body = match.group("body")
    new_body = body
    for key in ("ref", "track"):
        new_val = up_fields.get(key)
        old_val = our_fields.get(key)
        if new_val is None or new_val == old_val:
            continue
        if old_val is None:
            print(f"WARN: {rel}: no local '{key}:' field to update", file=sys.stderr)
            continue
        new_body, count = re.subn(
            rf"^([ \t]*{key}:[ \t]*).*$",
            lambda m, v=new_val: f"{m.group(1)}{v}",
            new_body,
            count=1,
            flags=re.MULTILINE,
        )
        if count != 1:
            raise RuntimeError(f"{rel}: failed to update '{key}:'")
        print(f"{rel}: {key} {old_val} -> {new_val}")

    if new_body != body:
        updated = our_text[: match.start("body")] + new_body + our_text[match.end("body") :]
        our_path.write_text(updated, encoding="utf-8")


def _mirror_patch_queue(upstream_root: Path, rel: str) -> None:
    up_dir = _reject_symlinks(upstream_root, rel)
    if not up_dir.is_dir():
        raise RuntimeError(f"{rel}: patch queue directory missing upstream")
    our_dir = ROOT / rel
    our_dir.mkdir(parents=True, exist_ok=True)

    upstream_files: dict[str, bytes] = {}
    for entry in sorted(up_dir.iterdir()):
        if entry.is_symlink():
            raise RuntimeError(f"{rel}/{entry.name}: upstream symlink rejected")
        if entry.is_file():
            upstream_files[entry.name] = entry.read_bytes()

    for name, data in upstream_files.items():
        dst = our_dir / name
        if not dst.exists() or dst.read_bytes() != data:
            action = "update" if dst.exists() else "add"
            dst.write_bytes(data)
            print(f"{rel}/{name}: {action}")

    for existing in sorted(our_dir.iterdir()):
        if not existing.is_file() or existing.name in upstream_files:
            continue
        if any(fnmatch.fnmatch(existing.name, pat) for pat in KEEP_PATCH_GLOBS):
            print(f"{rel}/{existing.name}: keep (local patch)")
            continue
        existing.unlink()
        print(f"{rel}/{existing.name}: remove")


def follow_dakota() -> None:
    data = _github_get_json(
        f"repos/{DAKOTA_REPO}/actions/workflows/build.yml/runs"
        "?branch=testing&event=push&status=success&per_page=1"
    )
    runs = data.get("workflow_runs") or []
    if not runs:
        raise RuntimeError(f"No successful push build.yml run found for {DAKOTA_REPO}")
    head_sha = runs[0]["head_sha"]
    print(f"Following {DAKOTA_REPO} testing @ {head_sha}")

    with tempfile.TemporaryDirectory(prefix="dakota-upstream-") as tmp:
        tmp_path = Path(tmp)
        subprocess.run(["git", "init", "-q"], cwd=tmp_path, check=True)
        subprocess.run(
            ["git", "remote", "add", "origin", f"https://github.com/{DAKOTA_REPO}.git"],
            cwd=tmp_path,
            check=True,
        )
        subprocess.run(
            ["git", "fetch", "--depth=1", "origin", head_sha],
            cwd=tmp_path,
            check=True,
        )
        subprocess.run(["git", "checkout", "-q", "FETCH_HEAD"], cwd=tmp_path, check=True)

        for rel in DAKOTA_JUNCTIONS:
            _update_junction_refs(tmp_path, rel)

        for rel in DAKOTA_PLUGIN_FILES:
            up_file = _reject_symlinks(tmp_path, rel)
            if not up_file.is_file():
                raise RuntimeError(f"{rel}: missing in upstream checkout")
            our_file = ROOT / rel
            our_file.parent.mkdir(parents=True, exist_ok=True)
            content = up_file.read_bytes()
            if not our_file.exists() or our_file.read_bytes() != content:
                our_file.write_bytes(content)
                print(f"{rel}: updated verbatim")

        for rel in DAKOTA_PATCH_QUEUES:
            _mirror_patch_queue(tmp_path, rel)


def _resolve_lact() -> tuple[str, str, str]:
    rel = _github_get_json(f"repos/{LACT_REPO}/releases/latest")
    tag = rel["tag_name"].strip()
    assets = rel.get("assets") or []
    chosen = None
    for distro in ("ubuntu-2604", "ubuntu-2404"):
        matches = [
            a for a in assets
            if a.get("name", "").startswith("lact-headless-")
            and a.get("name", "").endswith(f".amd64.{distro}.deb")
        ]
        if matches:
            chosen = matches[0]
            break
    if not chosen:
        raise RuntimeError(f"LACT {tag}: no lact-headless ubuntu-2604/2404 amd64 .deb asset")
    sha256 = _validate_sha256(chosen.get("digest") or "", f"LACT {tag}")
    url = f"github_files:{LACT_REPO}/releases/download/{tag}/{chosen['name']}"
    return tag, url, sha256


def _resolve_amdgpu_top() -> tuple[str, str, str]:
    rel = _github_get_json(f"repos/{AMDGPU_TOP_REPO}/releases/latest")
    tag = rel["tag_name"].strip()
    assets = rel.get("assets") or []
    matches = [
        a for a in assets
        if a.get("name", "").startswith("amdgpu_top-")
        and a.get("name", "").endswith("-x86_64-unknown-linux-gnu.tar.gz")
    ]
    if not matches:
        raise RuntimeError(f"amdgpu_top {tag}: no x86_64-unknown-linux-gnu.tar.gz asset")
    chosen = matches[0]
    sha256 = _validate_sha256(chosen.get("digest") or "", f"amdgpu_top {tag}")
    url = f"github_files:{AMDGPU_TOP_REPO}/releases/download/{tag}/{chosen['name']}"
    return tag, url, sha256


def _resolve_rocm_versions() -> str:
    html = _http_get_text(f"{RADEON_REPO}/rocm/apt/")
    vers = re.findall(r'href="(\d+\.\d+\.\d+)/"', html)
    if not vers:
        raise RuntimeError("Could not parse ROCm versions from repo.radeon.com/rocm/apt/")
    vers.sort(key=lambda v: tuple(int(x) for x in v.split(".")))
    return vers[-1]


def _parse_deb_packages(index_text: str) -> dict[str, tuple[str, str]]:
    out: dict[str, tuple[str, str]] = {}
    for block in index_text.strip().split("\n\n"):
        pkg = filename = sha256 = ""
        for line in block.splitlines():
            if line.startswith("Package: "):
                pkg = line.split(": ", 1)[1].strip()
            elif line.startswith("Filename: "):
                filename = line.split(": ", 1)[1].strip()
            elif line.startswith("SHA256: "):
                sha256 = line.split(": ", 1)[1].strip()
        if pkg and filename and sha256:
            out[pkg] = (filename, sha256)
    return out


def _replace_source_pin(text: str, url_prefix: str, new_url: str, new_ref: str, label: str) -> str:
    pattern = re.compile(
        rf"(^  url: )({re.escape(url_prefix)}[^\n]+)(\n  ref: )([0-9a-f]{{64}})",
        re.MULTILINE,
    )
    match = pattern.search(text)
    if not match:
        raise RuntimeError(f"{label}: could not locate url/ref block for prefix '{url_prefix}'")
    if len(pattern.findall(text)) != 1:
        raise RuntimeError(f"{label}: ambiguous multiple matches for prefix '{url_prefix}'")
    old_url, old_ref = match.group(2), match.group(4)
    if old_url == new_url and old_ref == new_ref:
        print(f"{label}: up to date ({new_ref[:12]})")
        return text
    print(f"{label}: {old_url} ({old_ref[:12]}) -> {new_url} ({new_ref[:12]})")
    return pattern.sub(rf"\g<1>{new_url}\g<3>{new_ref}", text, count=1)


def _fetch_apt_index(base_url: str, suites: tuple[str, ...] = ("resolute", "noble")) -> tuple[str, str]:
    last_err: Exception | None = None
    for suite in suites:
        url = f"{base_url}/dists/{suite}/main/binary-amd64/Packages"
        try:
            return suite, _http_get_text(url)
        except Exception as err:
            last_err = err
    raise RuntimeError(f"Could not fetch Packages index under {base_url} for suites {suites}: {last_err}")


def track_rocm() -> None:
    sysext_path = ROOT / "elements" / SYSEXT_EL
    text = sysext_path.read_text(encoding="utf-8")

    # Track latest ROCm APT release (prefer Ubuntu 26.04 resolute, fall back to 24.04 noble)
    rocm_ver = _resolve_rocm_versions()
    rocm_suite, rocm_index = _fetch_apt_index(f"{RADEON_REPO}/rocm/apt/{rocm_ver}")
    print(f"ROCm {rocm_ver}: using APT suite '{rocm_suite}'")
    pkgs = _parse_deb_packages(rocm_index)
    rocm_map = (
        ("comgr", f"comgr{rocm_ver}"),
        ("hip-runtime-amd", f"hip-runtime-amd{rocm_ver}"),
        ("hsa-rocr", f"hsa-rocr{rocm_ver}"),
        ("rocm-device-libs", f"rocm-device-libs{rocm_ver}"),
        ("rocm-opencl", f"rocm-opencl{rocm_ver}"),
        ("rocminfo", f"rocminfo{rocm_ver}"),
        ("rocprofiler-register", f"rocprofiler-register{rocm_ver}"),
        ("amd-smi-lib", f"amd-smi-lib{rocm_ver}"),
    )
    for stem, pkg_name in rocm_map:
        if pkg_name not in pkgs:
            raise RuntimeError(f"ROCm {rocm_ver}: package {pkg_name} not found in noble Packages index")
        filename, sha256 = pkgs[pkg_name]
        sha256 = _validate_sha256(sha256, pkg_name)
        new_url = f"radeon_repo:rocm/apt/{rocm_ver}/{filename}"
        pattern = re.compile(
            rf"(^  url: radeon_repo:rocm/apt/[^\n]+/{re.escape(stem)}[^\n]*\.deb)(\n  ref: )([0-9a-f]{{64}})",
            re.MULTILINE,
        )
        m = pattern.search(text)
        if not m:
            raise RuntimeError(f"Could not find {stem} pin in elements/{SYSEXT_EL}")
        if m.group(1) == f"  url: {new_url}" and m.group(3) == sha256:
            print(f"{pkg_name}: up to date ({sha256[:12]})")
        else:
            print(f"{pkg_name}: updated -> {new_url} ({sha256[:12]})")
            text = pattern.sub(rf"  url: {new_url}\g<2>{sha256}", text, count=1)

    text = re.sub(
        r"^(\s*rocm_ver:\s*)'[^']+'(\s*)$",
        rf"\g<1>'{rocm_ver}'\g<2>",
        text,
        count=1,
        flags=re.MULTILINE,
    )

    # Track latest amd-container-toolkit (prefer Ubuntu 26.04 resolute, fall back to 24.04 noble)
    ctk_suite, ctk_index = _fetch_apt_index(f"{RADEON_REPO}/amd-container-toolkit/apt")
    print(f"amd-container-toolkit: using APT suite '{ctk_suite}'")
    ctk_pkgs = _parse_deb_packages(ctk_index)
    if "amd-container-toolkit" in ctk_pkgs:
        filename, sha256 = ctk_pkgs["amd-container-toolkit"]
        sha256 = _validate_sha256(sha256, "amd-container-toolkit")
        new_url = f"radeon_repo:amd-container-toolkit/apt/{filename}"
        text = _replace_source_pin(
            text, "radeon_repo:amd-container-toolkit/apt/", new_url, sha256, "amd-container-toolkit"
        )

    # Track lact-headless and amdgpu_top
    lact_tag, lact_url, lact_sha = _resolve_lact()
    text = _replace_source_pin(
        text, f"github_files:{LACT_REPO}/releases/download/", lact_url, lact_sha, f"LACT ({lact_tag})"
    )
    top_tag, top_url, top_sha = _resolve_amdgpu_top()
    text = _replace_source_pin(
        text, f"github_files:{AMDGPU_TOP_REPO}/releases/download/", top_url, top_sha, f"amdgpu_top ({top_tag})"
    )

    sysext_path.write_text(text, encoding="utf-8")


def _parse_rocm_versions(sysext_text: str) -> dict[str, str]:
    out: dict[str, str] = {}
    m_rocm = re.search(r"^\s*rocm_ver:\s*'([^']+)'\s*$", sysext_text, re.MULTILINE)
    if not m_rocm:
        raise ValueError(f"Missing rocm_ver in elements/{SYSEXT_EL}")
    out["rocm"] = m_rocm.group(1)

    m_ctk = re.search(
        r"^  url: radeon_repo:amd-container-toolkit/apt/[^\n]*amd-container-toolkit_([^~_\s]+)",
        sysext_text,
        re.MULTILINE,
    )
    if not m_ctk:
        raise ValueError(f"Missing amd-container-toolkit pin in elements/{SYSEXT_EL}")
    out["amd_ctk"] = m_ctk.group(1)

    m_lact = re.search(
        rf"^  url: github_files:{re.escape(LACT_REPO)}/releases/download/([^/]+)/",
        sysext_text,
        re.MULTILINE,
    )
    if not m_lact:
        raise ValueError(f"Missing LACT pin in elements/{SYSEXT_EL}")
    out["lact"] = m_lact.group(1)

    m_top = re.search(
        rf"^  url: github_files:{re.escape(AMDGPU_TOP_REPO)}/releases/download/([^/]+)/",
        sysext_text,
        re.MULTILINE,
    )
    if not m_top:
        raise ValueError(f"Missing amdgpu_top pin in elements/{SYSEXT_EL}")
    out["amdgpu_top"] = m_top.group(1)
    return out


def print_versions() -> str:
    sysext_text = (ROOT / "elements" / SYSEXT_EL).read_text(encoding="utf-8")
    v = _parse_rocm_versions(sysext_text)
    summary = (
        f"ROCm {v['rocm']}, amd-ctk {v['amd_ctk']}, LACT {v['lact']}, amdgpu_top {v['amdgpu_top']}"
    )
    print(summary)
    return summary


def _read_extension_version(sysext_text: str) -> str:
    match = re.search(r"^\s*extension-version:\s*'([^']+)'\s*$", sysext_text, re.MULTILINE)
    if not match:
        raise ValueError(f"Could not find extension-version in {SYSEXT_EL}")
    return match.group(1)


def bump_version() -> str:
    today = datetime.now(timezone.utc).strftime("%Y.%m.%d")
    base_tag = f"v{today}"
    res = subprocess.run(
        ["git", "tag", "-l", f"{base_tag}*"],
        cwd=ROOT,
        check=True,
        text=True,
        capture_output=True,
    )
    existing_tags = {line.strip() for line in res.stdout.splitlines() if line.strip()}
    version_file = ROOT / "VERSION"
    current_version = (
        version_file.read_text(encoding="utf-8").strip() if version_file.exists() else ""
    )

    if base_tag not in existing_tags and (existing_tags or current_version != base_tag):
        new_tag = base_tag
    else:
        n = 1
        while f"{base_tag}.{n}" in existing_tags or (
            not existing_tags and current_version == f"{base_tag}.{n}"
        ):
            n += 1
        new_tag = f"{base_tag}.{n}"

    ver_no_v = new_tag.removeprefix("v")
    version_file.write_text(f"{new_tag}\n", encoding="utf-8")

    sysext_path = ROOT / "elements" / SYSEXT_EL
    sysext_text = sysext_path.read_text(encoding="utf-8")
    updated, count = re.subn(
        r"^(\s*extension-version:\s*)'[^']+'(\s*)$",
        rf"\g<1>'{ver_no_v}'\g<2>",
        sysext_text,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise ValueError(f"Expected single extension-version field in {SYSEXT_EL}")
    sysext_path.write_text(updated, encoding="utf-8")
    print(new_tag)
    return new_tag


def check_pins() -> None:
    sysext_path = ROOT / "elements" / SYSEXT_EL
    if not sysext_path.is_file():
        raise SystemExit(f"MISSING sysext element: elements/{SYSEXT_EL}")

    sysext_text = sysext_path.read_text(encoding="utf-8")
    refs = re.findall(r"^  ref: ([0-9a-f]{64})$", sysext_text, re.MULTILINE)
    if len(refs) != 11:
        raise SystemExit(f"Expected 11 SHA-256 source pins in elements/{SYSEXT_EL}, found {len(refs)}")
    v = _parse_rocm_versions(sysext_text)

    version_str = (ROOT / "VERSION").read_text(encoding="utf-8").strip().removeprefix("v")
    ext_ver = _read_extension_version(sysext_text)
    if version_str != ext_ver:
        raise SystemExit(
            f"VERSION MISMATCH: VERSION is '{version_str}', "
            f"but {SYSEXT_EL} extension-version is '{ext_ver}'"
        )
    print(
        f"Pins OK ({len(refs)} SHA-256s): ROCm={v['rocm']}, amd-ctk={v['amd_ctk']}, "
        f"LACT={v['lact']}, amdgpu_top={v['amdgpu_top']}, version={version_str}"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--follow-dakota",
        action="store_true",
        help="Sync Dakota junctions, plugin refs, and patch queues from latest green testing build",
    )
    parser.add_argument(
        "--track-rocm",
        action="store_true",
        help="Track latest ROCm APT packages, amd-container-toolkit, lact-headless, and amdgpu_top",
    )
    parser.add_argument(
        "--bump-version",
        action="store_true",
        help="Bump VERSION and extension-version to next UTC CalVer tag",
    )
    parser.add_argument(
        "--check-pins",
        action="store_true",
        help="Offline check that upstream pins are valid SHA-256s and VERSION/extension-version match",
    )
    parser.add_argument(
        "--print-versions",
        action="store_true",
        help="Print compact pinned ROCm, amd-ctk, LACT, and amdgpu_top version summary",
    )
    args = parser.parse_args(argv)

    if not any(
        (
            args.follow_dakota,
            args.track_rocm,
            args.bump_version,
            args.check_pins,
            args.print_versions,
        )
    ):
        parser.error("Specify at least one action flag")

    if args.follow_dakota:
        follow_dakota()
    if args.track_rocm:
        track_rocm()
    if args.bump_version:
        bump_version()
    if args.check_pins:
        check_pins()
    if args.print_versions:
        print_versions()
    return 0


if __name__ == "__main__":
    sys.exit(main())
