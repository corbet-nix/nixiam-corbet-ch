# SPDX-License-Identifier: MIT OR Apache-2.0
# pkgs/lldapdecl/package.nix
#
# lldapdecl, the declarative LLDAP applier from `corbet-infra/chqu`: the
# published static `x86_64-unknown-linux-musl` release, fetched by version
# and checksum (the release's `SHA256SUMS` line converted to SRI). Nothing
# is compiled here, and the binary stays byte-identical to the release.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:
let
  version = "0.1.1";
  target = "x86_64-unknown-linux-musl";
  file = "lldapdecl-v${version}-${target}";
in
stdenvNoCC.mkDerivation {
  pname = "lldapdecl";
  inherit version;

  src = fetchurl {
    url = "https://git.corbet.ch/corbet-infra/chqu/releases/download/lldapdecl-v${version}/${file}";
    hash = "sha256-1VFpot71Vctx9J/h2fltp9fRu3gDLiH8vSxF1zUvSbA=";
  };

  dontUnpack = true;
  dontBuild = true;
  # static musl binary: bytes stay identical to the published release
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/lldapdecl
    chmod 0555 $out/bin/lldapdecl
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    rc=0
    msg=$(env -i "$out/bin/lldapdecl" 2>&1 >/dev/null) || rc=$?
    if [ "$rc" -ne 1 ] || ! printf '%s' "$msg" | grep -q 'LLDAP_ADMIN_PASSWORD is required'; then
      echo "lldapdecl ${version} smoke check failed (exit $rc): $msg" >&2
      exit 1
    fi
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://forge.corbet.ch/corbet-infra/chqu";
    description = "Apply declared users, groups, memberships and schema attributes to LLDAP, then verify and report drift";
    mainProgram = "lldapdecl";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
