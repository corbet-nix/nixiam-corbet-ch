# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/bao-leaf-image.nix
#
# Eval-time check verifying lib/bao-leaf-image.nix defaults, name/tag overrides,
# and clean derivation evaluation without downloading or assembling image layers
# during evaluation checks.
{ pkgs, lib }:
let
  mkImage = import ../lib/bao-leaf-image.nix;
  defaultImg = mkImage { inherit pkgs; };
  customImg = mkImage {
    inherit pkgs;
    name = "example/bao-leaf";
    tag = "2";
  };

  checks = [
    {
      name = "default-image-name";
      ok = defaultImg.imageName == "bao-leaf";
      detail = "expected default imageName \"bao-leaf\", got ${builtins.toJSON defaultImg.imageName}";
    }
    {
      name = "default-image-tag";
      ok = defaultImg.imageTag == "1";
      detail = "expected default imageTag \"1\", got ${builtins.toJSON defaultImg.imageTag}";
    }
    {
      name = "custom-image-name-and-tag";
      ok = customImg.imageName == "example/bao-leaf" && customImg.imageTag == "2";
      detail = "expected example/bao-leaf:2, got ${customImg.imageName}:${customImg.imageTag}";
    }
    {
      name = "derivations-evaluate-distinctly";
      ok =
        builtins.isString (builtins.unsafeDiscardStringContext defaultImg.drvPath)
        && builtins.isString (builtins.unsafeDiscardStringContext customImg.drvPath)
        && defaultImg.drvPath != customImg.drvPath;
      detail = "expected distinct valid drvPaths for default and custom image parameters";
    }
  ];

  failed = builtins.filter (c: !c.ok) checks;
  report = lib.concatMapStringsSep "\n" (c: "  - ${c.name}: ${c.detail}") failed;
in
if failed != [ ] then
  throw ''
    nixiam bao-leaf-image check FAILED:
    ${report}
  ''
else
  pkgs.writeText "nixiam-bao-leaf-image-drvpath" (
    lib.concatStringsSep "\n" [
      (builtins.unsafeDiscardStringContext defaultImg.drvPath)
      (builtins.unsafeDiscardStringContext customImg.drvPath)
    ]
  )
