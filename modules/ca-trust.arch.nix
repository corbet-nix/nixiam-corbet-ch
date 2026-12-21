# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/ca-trust.arch.nix
#
# Arch / system-manager backend for nixiam.caTrust: installs each declared root
# CA PEM as a p11-kit trust anchor under /etc/ca-certificates/trust-source/anchors/
# and runs the distribution's `update-ca-trust` whenever any anchor file or the
# set of declared anchors changes (so removing an anchor also prunes the bundle).
{ config, lib, ... }:
let
  cfg = config.nixiam.caTrust;
  anchorPrefix = "ca-certificates/trust-source/anchors/";
  declaredAnchors = lib.sort lib.lessThan (
    lib.filter (lib.hasPrefix anchorPrefix) (lib.attrNames config.environment.etc)
  );
in
{
  imports = [ ./ca-trust.nix ];

  config = lib.mkIf cfg.enable {
    environment.etc = lib.mapAttrs' (
      name: path:
      lib.nameValuePair "${anchorPrefix}${name}.crt" {
        source = path;
      }
    ) cfg.anchors;

    systemd.services.nixiam-ca-trust = {
      description = "Rebuild the system trust store for declared CA anchors";
      wantedBy = [ "system-manager.target" ];
      restartTriggers = (lib.attrValues cfg.anchors) ++ [
        (builtins.toJSON declaredAnchors)
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        # system-manager gives units a Nix store PATH where update-ca-trust cannot
        # locate p11-kit's `trust` binary in /usr/bin (exits 127 without distro PATH).
        ExecStart = "/usr/bin/env PATH=/usr/bin:/usr/sbin /usr/bin/update-ca-trust";
      };
    };
  };
}
