# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/lldap.nix
#
# The LDAP identity directory this repo's other module (pocket-id.nix) and
# any external consumer (a mail server's LDAP-directory client, a git
# forge's LDAP auth, a Kubernetes dashboard's OIDC-via-pocket-id login --
# anything that wants one shared user/group store) ultimately authenticate
# against -- implemented today by lldap specifically (a lightweight,
# LDAP-speaking user/group store with its own small web admin UI). Named
# after the actual upstream project rather than an abstract "ldap-directory"
# role, matching this repo's convention (shared with its sibling nix* repos):
# a fake generic interface with exactly one implementation behind it
# documents a boundary that doesn't exist. If a second directory backend is
# ever added, it gets its own module.
#
# Non-goal, stated up front because it is easy to want the opposite: this
# module manages the lldap SERVER (the process, its listeners, its systemd
# unit) and nothing else. It deliberately exposes no options for declaring
# users, groups, group memberships, passwords, or alias VALUES -- the
# records living inside the directory are not process configuration, they are
# data. A declarative bootstrap that matches existing entries by DN and
# overwrites them on every apply can destroy user-managed state. Provision identity
# out-of-band, through lldap's own admin UI/API or a restore from backup,
# and treat the running database as live state you back up -- never as
# something Nix should assert into existence. (The DIRECTORY SCHEMA --
# which group DNs and attribute names your other services expect to find --
# is legitimately configuration and belongs in whatever module consumes it,
# e.g. a mail server's LDAP-directory client config; the schema and the
# records inside it are different things. This repo's own pocket-id module
# is a case in point from the OTHER direction: its LDAP-sync wiring -- bind
# DN, filters, attribute mapping -- is configured entirely out-of-band,
# through pocket-id's own admin UI/API, and stored encrypted in pocket-id's
# own database. See modules/pocket-id.nix's header for the full honesty
# note on why that's a real boundary, not a gap in either module.)
#
# Note for anyone writing a client against this directory: lldap lowercases
# every attribute name it returns over LDAP, regardless of how that
# attribute was created or named in lldap's own admin UI. A client that
# looks an attribute up by an exact, case-sensitive configured key (rather
# than case-insensitively) will silently miss a camelCase or PascalCase
# attribute name -- often in a way that only breaks HALF of a feature (e.g.
# inbound matching still works because a directory-side filter compares
# case-insensitively, while an outbound feature that indexes by the exact
# key comes up empty) rather than failing outright. This is lldap's own
# behavior, not a bug in any particular client, so it belongs in this
# module's documentation even though no option here is affected by it
# directly.
#
# Deviations from plain `services.lldap`, and why each one exists:
#
#   1. Static system user, uid/gid forced non-dynamic (see `uid` below for
#      the full failure chain this fixes). The correct long-term fix is a nixpkgs PR against
#      `services.lldap` itself; this module's override is a stopgap, not a
#      permanent home for the fix.
#   2. `StateDirectory=` dropped in favor of `ReadWritePaths=` when your
#      state directory is itself a bind mount rather than a plain directory
#      systemd is free to create (see `stateDirIsBindMount`).
#   3. `AmbientCapabilities`/`CapabilityBoundingSet` grant exactly the
#      capability needed to bind a privileged port, and only when
#      `ldapPort` actually is one -- mirroring nixnet's own pattern of
#      computing capabilities from what's actually configured rather than
#      granting them unconditionally.
#   4. The encryption key seed is wired via `EnvironmentFile`, because
#      lldap exposes no `_FILE`-suffixed variant for that one setting only
#      -- every other secret it takes has a normal `*_FILE` option this
#      module can point at a path instead.
#
# No pinned/patched lldap build ships here -- an override argument name tied to one nixpkgs
# revision is fragile: nixpkgs has renamed such arguments on an unrelated bump before, breaking
# evaluation outright. `package` below is a plain `pkgs.lldap` by default; see that option for
# the one real caveat that survives the simplification.
#
# A cross-host POSIX uid/gid registry -- a completely different question (a host/container
# uid/gid, not a human's login credential) -- also lives in this repo, as modules/posix.nix
# under the `nixiam.posix.*` prefix. It has no relationship to this module beyond sharing a
# repo and the `nixiam.*` prefix; see README's "Why posix folded back in" section for why that
# is the right shape for this repo specifically, and modules/posix.nix's own header for the
# registry itself.
#
# Split map (one concept per file; this file stays the entrypoint so
# `nixosModules.lldap` keeps pointing at the same path):
#
#   modules/lldap/identity.nix -- `domain` + `baseDn`/`adminUser`/`adminEmail`
#   modules/lldap/network.nix  -- `ldapHost`/`ldapPort`/`httpHost`/`httpPort`/`exposeOnInterfaces`
#   modules/lldap/server.nix   -- `package`, credentials, `uid`/`gid`, state, `dependsOnUnits`
#
# The service wiring itself (services.lldap, the static user, the firewall
# rules, the interface check, the systemd overrides) stays here, next to the
# only config block, so the mechanism reads in one place.
#
{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.nixiam.lldap;

  # Best-effort, boot-time-only check for `exposeOnInterfaces` -- see that
  # option's description for the failure this is trying to catch. Interface names are plain strings to the Nix
  # module system; nothing at build time can check they name a real,
  # live interface (many VPN/mesh overlay interfaces are created by a
  # userspace daemon at runtime and never appear in any static NixOS
  # network config at all), so this can only ever be a runtime, advisory
  # check -- never promote it to a hard failure, since a legitimately slow-
  # starting overlay network at boot would look identical to a genuinely
  # wrong name.
  interfaceCheckScript = pkgs.writeShellScript "nixiam-lldap-interface-check" ''
    set -euo pipefail
    ${concatMapStringsSep "\n" (ifn: ''
      if ! ${pkgs.iproute2}/bin/ip link show ${escapeShellArg ifn} >/dev/null 2>&1; then
        echo "nixiam lldap: exposeOnInterfaces names '${ifn}', but no such interface exists on this host (checked at boot)." >&2
        echo "  The firewall rule for it is harmless but INERT right now -- port ${toString cfg.ldapPort} is not actually reachable via '${ifn}'." >&2
        echo "  If this interface is brought up later by something else (a VPN client that starts after this check), this warning is stale; if it never appears, the name is wrong." >&2
      fi
    '') cfg.exposeOnInterfaces}
  '';
in
{
  imports = [
    ./lldap/identity.nix
    ./lldap/network.nix
    ./lldap/server.nix
  ];

  options.nixiam.lldap = {
    enable = mkEnableOption ''
      the LDAP identity directory (implemented by lldap) backing this
      repo's identity infrastructure
    '';
  };

  config = mkIf cfg.enable {
    services.lldap = {
      enable = true;
      package = cfg.package;

      # Admin password is (re)applied only on lldap's own first start; from
      # then on the running directory is the source of truth, since the UI
      # lets the admin change it. Silences upstream's warning about exactly
      # that drift, which here is expected, not a misconfiguration -- see
      # `adminPasswordFile`'s own description.
      silenceForceUserPassResetWarning = true;

      settings = {
        ldap_host = cfg.ldapHost;
        ldap_port = cfg.ldapPort;
        http_host = cfg.httpHost;
        http_port = cfg.httpPort;
        ldap_base_dn = cfg.baseDn;
        ldap_user_dn = cfg.adminUser;
        ldap_user_email = cfg.adminEmail;
        database_url = cfg.databaseUrl;
      };

      environment = {
        LLDAP_JWT_SECRET_FILE = cfg.jwtSecretFile;
        LLDAP_LDAP_USER_PASS_FILE = cfg.adminPasswordFile;
      };
    };

    # Static system user/group -- see `uid`'s description for the failure
    # chain this fixes. `isSystemUser = true` (as opposed to leaving
    # `DynamicUser = true`, upstream's own default) is what makes this a
    # real, static user that exists before systemd-tmpfiles runs, whether
    # or not a fixed number is pinned below.
    users.users.lldap = {
      isSystemUser = true;
      group = "lldap";
    }
    // optionalAttrs (cfg.uid != null) { uid = cfg.uid; };

    users.groups.lldap = optionalAttrs (cfg.gid != null) { gid = cfg.gid; };

    networking.firewall.interfaces = genAttrs cfg.exposeOnInterfaces (_: {
      allowedTCPPorts = [ cfg.ldapPort ];
    });

    # Best-effort warning for a stale/renamed entry in `exposeOnInterfaces`
    # -- see that option's description. Deliberately never fails the boot;
    # a wrong name here means a firewall rule is silently inert, not that
    # the service itself is broken.
    systemd.services.nixiam-lldap-interface-check = mkIf (cfg.exposeOnInterfaces != [ ]) {
      description = "Check that nixiam.lldap.exposeOnInterfaces names live interfaces";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${interfaceCheckScript}";
      };
    };

    systemd.services.lldap = {
      after = cfg.dependsOnUnits;
      requires = cfg.dependsOnUnits;

      serviceConfig = {
        DynamicUser = mkForce false;
        User = mkForce "lldap";
        Group = mkForce "lldap";
        # Bind capability granted only when actually binding a privileged
        # port -- mirrors nixnet's own pattern (see core.nix's
        # needsNetAdmin/needsNetRaw) of computing capabilities from what's
        # actually configured rather than granting them unconditionally.
        AmbientCapabilities = optional (cfg.ldapPort < 1024) "CAP_NET_BIND_SERVICE";
        CapabilityBoundingSet = optional (cfg.ldapPort < 1024) "CAP_NET_BIND_SERVICE";
        # lldap has no `_FILE` variant for LLDAP_KEY_SEED -- see
        # `keySeedEnvFile`'s own description for why this is the one
        # secret wired this way instead of via `environment` above.
        EnvironmentFile = cfg.keySeedEnvFile;
      }
      // optionalAttrs cfg.stateDirIsBindMount {
        StateDirectory = mkForce "";
        ReadWritePaths = [ cfg.stateDir ];
      };
    };
  };
}
