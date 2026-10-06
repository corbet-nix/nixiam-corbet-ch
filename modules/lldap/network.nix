# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/lldap/network.nix
#
# The two listeners (`ldapHost`/`ldapPort` for LDAP, `httpHost`/`httpPort`
# for the admin web UI / REST API) and `exposeOnInterfaces` (the
# firewall-side half of the bind-wide-but-scoped pattern).
# Split out of modules/lldap.nix -- see its header for the server-vs-data
# boundary, the LDAP-attribute note, and the deviation list. Imported by it,
# never composed alone.
{ lib, ... }:

with lib;

{
  options.nixiam.lldap = {
    ldapHost = mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = ''
        Address lldap's LDAP listener binds. Defaults to loopback-only,
        the safe choice for a fresh install. If other hosts need to reach
        this directory at all (the entire point of running a shared
        identity store), lldap gives you exactly one address to bind --
        there is no per-interface bind list -- so the documented pattern
        here is to bind wide (typically `"0.0.0.0"`) and then scope who
        can actually reach it via `exposeOnInterfaces` below, rather than
        trying to pick one "right" interface address by hand.

        Whatever you choose: lldap speaks plain LDAP only on this listener
        -- there is no LDAPS here, upstream or in this module. Binding
        beyond loopback without some other layer of transport encryption
        already in front of it (a VPN/mesh overlay, an SSH tunnel, a
        reverse proxy doing STARTTLS/TLS termination) means directory
        contents and bind credentials cross the network in the clear.
      '';
    };

    ldapPort = mkOption {
      type = types.port;
      default = 389;
      description = ''
        LDAP listen port. Standard plain-LDAP port; see `ldapHost` for why
        this module never configures LDAPS and what to put in front of
        this port instead if it needs to leave loopback.
      '';
    };

    httpHost = mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = ''
        Address lldap's admin web UI / REST API binds. Kept loopback-only
        by default -- the API and UI carry their own session/auth model,
        but there is no reason to expose them more widely than whatever
        actually needs to reach them; front this with your own reverse
        proxy (adding TLS and, ideally, an additional access boundary) if
        you need it reachable beyond this host.
      '';
    };

    httpPort = mkOption {
      type = types.port;
      default = 17170;
      description = "Port lldap's admin web UI / REST API binds, on `httpHost`.";
    };

    exposeOnInterfaces = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = ''
        Interface names to open `ldapPort` on, via
        `networking.firewall.interfaces.<name>.allowedTCPPorts` -- the
        firewall-side half of the bind-wide-but-scoped pattern described
        on `ldapHost`. Left empty by default: NixOS's firewall does not
        open a port anywhere just because a service binds it, so an empty
        list here means the port stays closed on every interface
        regardless of what `ldapHost` is set to.

        This exists, and is checked at boot (see below), because of a
        real failure mode worth designing around: an earlier deployment
        of this exact pattern named a specific VPN/mesh overlay interface
        here, then migrated to a different VPN product entirely (a
        different interface name) without updating this setting. NixOS
        accepted the stale name without complaint -- interface names are
        just strings to the module system, nothing at build time checks
        they correspond to a real, live interface -- so the rule kept
        referencing an interface that no longer existed on the box, and
        this entire defense-in-depth firewall layer was silently absent
        for an unknown period, discovered only much later rather than at
        the time of the migration. Every listed interface is checked
        against what's actually live on the host at boot (a systemd
        oneshot, logged to the journal, never fatal -- see the module
        implementation); it cannot catch an interface that only comes up
        later at runtime, but it does catch exactly the "renamed and
        forgotten" case that went unnoticed for so long here.
      '';
    };
  };
}
