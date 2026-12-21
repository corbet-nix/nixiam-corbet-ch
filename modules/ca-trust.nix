# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/ca-trust.nix
#
# Shared backend-neutral option schema and assertions for nixiam.caTrust.
# Takes { config, lib, ... }, NO pkgs.
{ config, lib, ... }:
let
  cfg = config.nixiam.caTrust;
in
{
  options.nixiam.caTrust = {
    enable = lib.mkEnableOption "installation of internal root CA certificates into the host trust store";

    anchors = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = { };
      description = ''
        Each attribute maps a logical anchor name (e.g. "example-internal-ca-r1")
        to a public PEM root certificate file path.

        Anchor names must match [a-z0-9][a-z0-9._-]* and contain no "..".
        An empty anchors set when enable = true is allowed: an Arch host
        removing its last declared anchor still relies on the restartTriggers
        anchor list change to invoke update-ca-trust and prune the old bundle.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions =
      map (name: {
        assertion = builtins.match "[a-z0-9][a-z0-9._-]*" name != null && !(lib.hasInfix ".." name);
        message = "nixiam.caTrust.anchors.${name}: anchor name must match [a-z0-9][a-z0-9._-]* and contain no '..'";
      }) (lib.attrNames cfg.anchors)
      ++ map (name: {
        assertion = builtins.pathExists cfg.anchors.${name};
        message = "nixiam.caTrust.anchors.${name}: certificate file ${toString cfg.anchors.${name}} does not exist";
      }) (lib.attrNames cfg.anchors);
  };
}
