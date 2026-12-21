# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/ca-trust.nixos.nix
#
# NixOS backend for nixiam.caTrust: adds every declared root CA PEM path to
# NixOS's upstream `security.pki.certificateFiles`.
{ config, lib, ... }:
let
  cfg = config.nixiam.caTrust;
in
{
  imports = [ ./ca-trust.nix ];

  config = lib.mkIf cfg.enable {
    security.pki.certificateFiles = lib.attrValues cfg.anchors;
  };
}
