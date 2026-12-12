# SPDX-License-Identifier: MIT OR Apache-2.0
# pkgs/openbao/package.nix
#
# OpenBao 2.7.1 (the Vault fork), the server and the `bao` command line: the upstream release,
# fetched by version and checksum. Nothing is compiled here. Upstream builds one static executable
# (CGO_ENABLED=0, build tag `ui`: the web UI is inside it), so nothing is patched and the binary
# stays byte-identical to the release.
#
# TO MOVE TO A NEW RELEASE: change `version` and both hashes together. A hash is the asset's line
# in the release's `checksums.txt` as SRI (`nix hash convert --hash-algo sha256 --from base16
# --to sri <hex>`). Check the release's signatures first: `checksums.txt.gpgsig` with the key
# `openbao-gpg-pub-<date>.asc` of the release, and `checksums.txt.sigstore.json` with
# `cosign verify-blob --bundle` (identity
# `https://github.com/openbao/openbao/.github/workflows/release.yml@refs/heads/(main|release/.+)`,
# issuer `https://token.actions.githubusercontent.com`).
{
  lib,
  stdenvNoCC,
  fetchurl,
  installShellFiles,
  versionCheckHook,
}:
let
  version = "2.7.1";
  # per system: the release asset's platform part and its checksums.txt line as SRI
  assets = {
    x86_64-linux = {
      platform = "linux_amd64";
      hash = "sha256-Di8c4Q0STgMRK1DdL77Gt4ADeDJTvDqRWHk4850eIkM=";
    };
    aarch64-linux = {
      platform = "linux_arm64";
      hash = "sha256-KzgH2Q8iTfBdT+H97efwUtIidZbGSKVr0pE4H4/QGEA=";
    };
  };
  asset =
    assets.${stdenvNoCC.hostPlatform.system}
      or (throw "openbao ${version}: no release asset for ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "openbao";
  inherit version;

  src = fetchurl {
    url = "https://github.com/openbao/openbao/releases/download/v${version}/openbao_${version}_${asset.platform}.tar.gz";
    inherit (asset) hash;
  };
  # the tarball holds the files at its top level
  sourceRoot = ".";

  nativeBuildInputs = [ installShellFiles ];
  dontBuild = true;
  # the binary stays byte-identical to the release (static: nothing to patch, nothing to strip)
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 bao $out/bin/bao
    installShellCompletion --bash --name bao <(echo complete -C "$out/bin/bao" bao)
    runHook postInstall
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgram = "${placeholder "out"}/bin/bao";
  doInstallCheck = true;

  meta = {
    homepage = "https://www.openbao.org/";
    description = "Open source, community-driven fork of Vault managed by the Linux Foundation";
    changelog = "https://github.com/openbao/openbao/blob/v${version}/CHANGELOG.md";
    license = lib.licenses.mpl20;
    mainProgram = "bao";
    platforms = builtins.attrNames assets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
