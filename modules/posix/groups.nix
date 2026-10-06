# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/posix/groups.nix
#
# `nixiam.posix.groups` (cross-host shared groups), `nixiam.posix.deviceGroups`
# (platform-named device/session/admin groups, opposite number policy),
# `nixiam.posix.deviceGroupRange`, and the read-only `nixiam.posix.allGroups` lookup
# surface over both tables. Split out of modules/posix.nix -- see its header for the
# purity invariant and the fold-back history. Imported by it, never composed alone.
{ config, lib, ... }:

with lib;

let
  cfg = config.nixiam.posix;

  groupSubmodule = types.submodule {
    options = {
      gid = mkOption {
        type = types.int;
        description = ''
          The one authoritative gid for this shared group. Required, with
          no default, for the same reason identities require an explicit
          uid: allocation is a fleet decision and must never depend on a
          host's local creation order.
        '';
      };

      encountered = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "the distro-wide users group is fixed at gid 100";
        description = ''
          Set this only when the gid was encountered rather than chosen,
          and state where it comes from. Presence of the reason exempts
          this group from `identityRange`; absence means the private band
          applies. This is the group analogue of
          `identities.<name>.encountered`, and deliberately uses a reason
          string rather than a boolean so the exception remains auditable.
        '';
      };
    };
  };
in
{
  options.nixiam.posix = {
    groups = mkOption {
      type = types.attrsOf groupSubmodule;
      default = { };
      example = {
        shared-readers.gid = 3100;
      };
      description = ''
        Cross-host GROUP number convergence, independent of the per-app
        `identities` above -- one structured entry per group that
        exist to be shared BETWEEN identities or hosts (a group several
        otherwise-unrelated services are members of so they can read a
        common tree), rather than one identity's own primary group.

        This matters for exactly the same wire-level reason `domain`
        matters above, but for a completely different protocol path:
        NFS's AUTH_SYS security flavor authenticates a request by sending
        the calling uid/gid as plain NUMBERS, with no name lookup and no
        idmapd involvement at all. If the SAME group name resolves to
        DIFFERENT gid numbers on two machines that share an NFS export,
        each machine's kernel still faithfully checks "does the caller's
        numeric gid match the file's numeric gid" -- and gets a different
        answer depending on which machine asked, silently granting access
        on one and denying it on the other, or worse, granting the WRONG
        access because gid 3100 happens to mean something else entirely
        on the machine that drifted. This has been observed across a
        real, small multi-machine deployment: a group left to auto-allocate
        independently on each host ended up numbered differently on each
        one, and reconverging it required an explicit rename pass on
        every machine that had drifted, after the mismatch was already
        causing wrong access. Declaring the number once, here, and having
        every host's own group definition reference
        `config.nixiam.posix.groups.<name>.gid` instead of a literal, is what
        makes that drift structurally impossible instead of something to
        remember to check.
      '';
    };

    deviceGroups = mkOption {
      type = types.attrsOf types.int;
      default = { };
      example = {
        video = 401;
        render = 402;
        input = 404;
      };
      description = ''
        Groups whose NAME is fixed by the platform -- the device, session and admin groups a distro
        and its udev rules already know about (`wheel`, `video`, `render`, `audio`, `input`, `kvm`,
        `seat`, `storage`, `tty`, ...). Split out of `groups` because the two tables need OPPOSITE
        number policies, not because they are conceptually different kinds of thing.

        A device group must sit LOW, below the floor a distro's dynamic allocator starts from
        (`SYS_GID_MIN`, 500 on Arch), so that `systemd-sysusers` can never allocate into the band
        and undo the convergence. A shared group in `groups` must sit HIGH, in the same
        deliberately-reserved band as `identities`, for the opposite reason: nothing else hands
        those numbers out.

        One table with one policy could only serve both by checking neither, which is what it did.
      '';
    };

    deviceGroupRange = mkOption {
      type = types.submodule {
        options = {
          lower = mkOption {
            type = types.ints.positive;
            default = 400;
          };
          upper = mkOption {
            type = types.ints.positive;
            default = 499;
          };
        };
      };
      default = { };
      description = ''
        The band `deviceGroups` numbers must fall inside. The upper bound matters more than the
        lower: it must stay below the lowest `SYS_GID_MIN` among the distros in the fleet (500 on
        Arch), because above that line a package install can dynamically allocate the same number
        for something else and the whole point of pinning is lost.
      '';
    };

    # A single lookup surface over all three tables. The split above is about which NUMBER POLICY
    # applies, never about where a consumer has to look: a dataset can be owned by a device group
    # or a shared one, and a resolver that had to know which table a name lived in would be
    # answering a question about this module's internals rather than about the fleet.
    allGroups = mkOption {
      type = types.attrsOf types.int;
      readOnly = true;
      default = cfg.deviceGroups // mapAttrs (_: group: group.gid) cfg.groups;
      defaultText = "deviceGroups // mapAttrs (_: group: group.gid) groups";
      description = ''
        Every declared group name to its gid, `deviceGroups` and `groups` merged. Read-only, and
        the thing a consumer resolving a group NAME should read -- see `nixstorage`'s reconciler
        and `nixmail`'s stalwart module, both of which resolve a name they were given rather than
        choosing which table it ought to have come from.
      '';
    };
  };
}
