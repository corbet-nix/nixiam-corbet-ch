# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/lldap/server.nix
#
# How the server itself runs: `package`, the three secret paths
# (`jwtSecretFile`, `adminPasswordFile`, `keySeedEnvFile`), the static
# system identity (`uid`/`gid`), state (`databaseUrl`, `stateDir`,
# `stateDirIsBindMount`), and `dependsOnUnits`.
# Split out of modules/lldap.nix -- see its header for the server-vs-data
# boundary, the LDAP-attribute note, and the deviation list. Imported by it,
# never composed alone.
{ lib, pkgs, ... }:

with lib;

{
  options.nixiam.lldap = {
    package = mkPackageOption pkgs "lldap" {
      extraDescription = ''
        lldap's on-disk SQLite schema is versioned, and a version jump can
        bump the schema; migrations are one-way. Pinning this to a
        version older than the one that last wrote an existing database
        will fail to open it (or, in some historical lldap releases,
        silently downgrade the schema) rather than reading it correctly.
        If you are restoring state from a backup or moving a database
        between hosts, match this package's lldap version to whichever
        version last wrote that database before changing anything else.
      '';
    };

    jwtSecretFile = mkOption {
      type = types.path;
      description = ''
        Path to a file containing lldap's JWT signing secret (used to
        sign session tokens issued by the admin web UI / REST API). No
        default -- provisioning a real secret here is entirely your
        responsibility. Must exist and be readable before lldap's unit
        starts; list whatever provisions it in `dependsOnUnits` below.
      '';
    };

    adminPasswordFile = mkOption {
      type = types.path;
      description = ''
        Path to a file containing the admin account's password. Read once
        at first start (`silenceForceUserPassResetWarning` is set below
        because after that first start, the running directory -- not this
        file -- is the source of truth for the admin password; lldap's own
        upstream warning exists to flag exactly that kind of drift, which
        here is expected and accepted, not a misconfiguration). No default
        -- see `jwtSecretFile` for the same provisioning expectation.
      '';
    };

    keySeedEnvFile = mkOption {
      type = types.path;
      description = ''
        Path to an EnvironmentFile-format file containing exactly one
        line, `LLDAP_KEY_SEED=<seed>`. This is wired via `EnvironmentFile`
        rather than a `*_FILE`-style path option like the two above
        because lldap exposes no `_FILE` variant for this one setting --
        it is the sole exception among lldap's secrets. The seed is used
        to derive the private key that encrypts every user password
        stored in lldap's database.

        CRITICAL: this value MUST remain exactly what it was when the
        database was first created (or last had its passwords encrypted).
        Rotating it does not re-encrypt anything with a new key -- it
        makes every already-stored password hash permanently
        undecryptable, i.e. every user is locked out simultaneously with
        no in-place recovery short of resetting every password from
        scratch. Treat this file with at least as much care as the
        database itself: back it up alongside it, and never regenerate it
        as a matter of routine secret rotation.
      '';
    };

    uid = mkOption {
      type = types.nullOr types.int;
      default = null;
      description = ''
        Fixed uid for the lldap system user, or `null` to let NixOS
        allocate one automatically. Either way, this module always
        creates a STATIC system user (`isSystemUser = true`) and
        explicitly forces `DynamicUser = false` on the service below --
        never left at upstream's own default.

        Why this matters: `services.lldap` upstream defaults to
        `DynamicUser = true`. Under DynamicUser, the
        `lldap` user does not exist yet at the point `systemd-tmpfiles`
        runs at boot, so any tmpfiles rule that chowns lldap's data
        directory to that user (needed whenever the directory is, say, a
        pre-existing bind mount rather than something systemd creates
        itself) fails outright with "Unknown user 'lldap'". The directory
        is left `root:root 0700`, and lldap -- now running as some
        transient, per-boot uid -- cannot open its own SQLite database:
        `(code: 14) unable to open database file`. The failure then
        surfaces nowhere near its actual cause: every authenticated LDAP
        bind against the directory (an SSO service's sync job, anything
        else logging in) fails with LDAP code 49, "Invalid Credentials" --
        which reads exactly like a wrong-password problem and sends
        whoever's debugging it looking at credentials, not filesystem
        ownership, for however long it takes to notice the connection.

        Forcing a static user removes the ordering hazard entirely: the
        user exists before tmpfiles ever runs, so ownership is always
        correct regardless of boot order. Set a fixed number only if it
        needs to match whatever uid already owns files on disk (e.g.
        moving this same data to a different host); otherwise `null`
        (auto-allocated, but still static, never dynamic) is fine.

        The correct long-term fix is a nixpkgs PR making
        `services.lldap`'s own default a static user; this option is a
        working stopgap for consumers of this module in the meantime, not
        a claim that this is where the fix should permanently live.
      '';
    };

    gid = mkOption {
      type = types.nullOr types.int;
      default = null;
      description = ''
        Fixed gid for the lldap system group, or `null` to auto-allocate.
        See `uid` for why this module forces a static (non-dynamic) user
        and group regardless of whether either number is pinned.
      '';
    };

    databaseUrl = mkOption {
      type = types.str;
      default = "sqlite:///var/lib/lldap/users.db?mode=rwc";
      description = ''
        lldap's `database_url` setting. The default assumes `stateDir`
        is left at its own default; if you change `stateDir`, update this
        to match -- the two are not automatically kept in sync (lldap
        reads this as an opaque connection string; it has no notion of
        `stateDir` as a separate concept at all).
      '';
    };

    stateDir = mkOption {
      type = types.path;
      default = "/var/lib/lldap";
      description = "Directory lldap keeps its SQLite database and other state in.";
    };

    stateDirIsBindMount = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Set true if `stateDir` is a bind mount from elsewhere (a separate
        data disk/dataset mounted at boot by something outside this
        module) rather than a plain directory systemd itself is free to
        create and own via `StateDirectory=`. The two cases need
        genuinely different systemd wiring, not just a different path
        string:

        - `false` (default, the common case): this module lets upstream's
          `StateDirectory=` mechanism create and own `stateDir` under
          systemd's normal `/var/lib` management, same as most services.
        - `true`: upstream's `ProtectSystem = "strict"` makes the whole
          `/var/lib` tree read-only to the service except for whatever
          `StateDirectory=` itself created. A directory that already
          existed before systemd got there (your bind mount) is not that
          -- so this module drops `StateDirectory=` entirely and grants
          `ReadWritePaths = [ stateDir ]` instead, which punches exactly
          one hole through the read-only tree for the path that's already
          there, without loosening anything else in the hardening
          profile. Get this flag backwards (`false` against a directory
          that is actually a bind mount) and `ProtectSystem = "strict"`
          simply makes that pre-existing directory read-only to the
          service, since nothing ever granted it the exemption --
          lldap fails to write its own database, the same
          "unable to open database file" symptom described on `uid`, for
          a completely different underlying reason.
      '';
    };

    dependsOnUnits = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = ''
        Extra systemd units lldap depends on -- typically whatever unit
        provisions `jwtSecretFile`, `adminPasswordFile`, and
        `keySeedEnvFile` at boot (a secrets-fetch service, a
        sops-nix/agenix activation, or anything else that writes those
        paths before this service starts). Wired into both `after` and
        `requires` below, deliberately: `after` alone only delays lldap
        relative to that unit, it does not verify the unit actually
        reached an active state first. Because `EnvironmentFile =
        keySeedEnvFile` makes a genuinely missing file a hard failure at
        start time (systemd refuses to start the unit at all) rather than
        a silent partial-config start, listing your secrets unit here
        turns "lldap fails and restarts in a loop right after every boot
        until secrets happen to show up" into "lldap correctly waits for
        secrets, then starts once".
      '';
    };
  };
}
