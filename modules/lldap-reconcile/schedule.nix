# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/lldap-reconcile/schedule.nix
#
# When the reconciler runs and what it waits for: `dependsOnUnits`,
# `onBootSec`, and `interval`.
# Split out of modules/lldap-reconcile.nix -- see its header for what the
# reconciler touches, what it never deletes, and where the API facts were
# learned. Imported by it, never composed alone.
{ lib, ... }:

with lib;

{
  options.nixiam.lldapReconcile = {
    dependsOnUnits = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = ''
        Extra systemd units this reconciler depends on -- typically
        whatever unit provisions `credentialFile` (a sops-nix/agenix
        activation, a secrets-fetch service), and `lldap.service` itself
        when this reconciler runs co-located with it. Wired into both
        `after` and `requires` below, same reasoning as `nixiam.lldap`'s
        own `dependsOnUnits` in this repo: `after` alone only delays this
        unit relative to that one, it does not verify the dependency
        actually reached an active state first. Left empty by default
        because this reconciler CAN run against a remote lldap on a
        different host, where there is no local unit to depend on at all.
      '';
    };

    onBootSec = mkOption {
      type = types.str;
      default = "5min";
      description = "Delay after boot before the first reconcile.";
    };

    interval = mkOption {
      type = types.str;
      default = "30min";
      description = ''
        `OnUnitActiveSec` between reconciles. Declared humans change far
        less often than the netbird peer list this timer shape was copied
        from (see this module's header), so 30 minutes trades promptness
        for not hammering lldap's own admin API on a cadence nothing here
        needs.
      '';
    };
  };
}
