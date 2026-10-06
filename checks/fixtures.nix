# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/fixtures.nix
#
# Shared fixtures for every check group below: plain data, no modules, no builders.
# Moved here verbatim from ./default.nix. A fixture that stops matching reality fails
# the group that consumes it by name under `nix flake check`.

{ lib }:

rec {
  # Stubs NixOS demands of any bootable system. Not a machine anyone would run -- it exists so a
  # module can type-check entirely on its own.
  bareStubs = {
    fileSystems."/" = {
      device = "nodev";
      fsType = "tmpfs";
    };
    boot.loader.grub = {
      enable = true;
      devices = [ "nodev" ];
    };
    networking.hostName = "example-node";
    system.stateVersion = "25.05";
  };

  validRegistry = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      identities = {
        example-app = {
          uid = 3000;
        };
        example-linuxserver-app = {
          uid = 3001;
          variant = "puid";
        };
      };
      groups.shared-readers.gid = 3100;
    };
  };

  domainUnset = {
    nixiam.posix = {
      enable = true;
      identities.example-app.uid = 3000;
    };
  };

  baselineWithMissingPackage = {
    nixiam.packages.baseline = [
      "age"
      "sops"
      "sudo"
      "bitwarden-cli"
      "rbw"
      "definitely-does-not-exist-in-nixpkgs"
    ];
  };

  # The OTHER way a name fails to resolve: present in nixpkgs, but throwing when forced. See
  # modules/packages.nixos.nix's own `forceable` for why presence alone cannot be the test.
  #
  # `ghostwriter` is a real `throw`-aliased name in nixpkgs today (renamed upstream), which is
  # what makes this fixture exercise the FORCING path rather than the absence path above. nixpkgs
  # eventually deletes such aliases outright; on the day that happens this fixture stops being a
  # throw and becomes an absent name, and the check below still passes for the other reason. It
  # degrades into a duplicate of the absence test rather than going spuriously red -- so it never
  # needs chasing, it only quietly stops proving the second path.
  baselineWithThrowingPackage = {
    nixiam.packages.baseline = [
      "age"
      "sops"
      "sudo"
      "ghostwriter"
    ];
  };

  uidCollision = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      identities = {
        a = {
          uid = 3000;
        };
        b = {
          uid = 3000;
        };
      };
    };
  };

  # b's EXPLICIT gid (3000) collides with a's UPG-resolved gid (a has no gid set, so it resolves
  # to a's own uid, 3000) -- the collision this fixture exercises only exists after UPG
  # resolution, never as two identical literal `gid` fields.
  gidCollision = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      identities = {
        a = {
          uid = 3000;
        };
        b = {
          uid = 3001;
          gid = 3000;
        };
      };
    };
  };

  encounteredGroup = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      groups.users = {
        gid = 100;
        encountered = "the distro-wide users group is fixed at gid 100";
      };
    };
  };

  chosenGroupOutsidePrivateBand = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      groups.users.gid = 100;
    };
  };

  encounteredGroupCollision = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      identities.example = {
        uid = 100;
        encountered = "an upstream image fixes this account at uid/gid 100";
      };
      groups.users = {
        gid = 100;
        encountered = "the distro-wide users group is fixed at gid 100";
      };
    };
  };

  encounteredAppliedGroup = lib.recursiveUpdate encounteredGroup {
    nixiam.posix.governs = [ "users" ];
    users.groups.users.gid = 100;
  };

  mismatchedEncounteredAppliedGroup = lib.recursiveUpdate encounteredGroup {
    nixiam.posix.governs = [ "users" ];
    users.groups.users.gid = 101;
  };

  # ── fixtures shared by the users-registry / lldap-reconcile groups ─────────────────────────

  validUsersWithPosix = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      identities.example-app.uid = 3000;
    };
    nixiam.users.alice = {
      posixIdentity = "example-app";
      displayName = "Alice Example";
      email = "alice@example.com";
      groups = [ "admins" ];
    };
  };

  danglingPosixIdentity = {
    nixiam.posix = {
      enable = true;
      domain = "example.com";
      identities.example-app.uid = 3000;
    };
    nixiam.users.alice = {
      posixIdentity = "no-such-identity";
      displayName = "Alice Example";
      email = "alice@example.com";
    };
  };

  # The identical unresolved reference as danglingPosixIdentity above, but composed WITHOUT
  # posixModule at all (see the users-registry group below) -- this is the fixture that must
  # build FINE, proving nixiam.users can be adopted before nixiam.posix is ever imported.
  unresolvedPosixIdentityNoPosixModule = {
    nixiam.users.alice = {
      posixIdentity = "no-such-identity";
      displayName = "Alice Example";
      email = "alice@example.com";
    };
  };

  contradictoryRemoval = {
    nixiam.users.alice = {
      enable = true;
      acknowledgeRemoval = "test fixture -- should never build";
      displayName = "Alice Example";
      email = "alice@example.com";
    };
  };

  lldapReconcileStorePath = {
    nixiam.lldapReconcile = {
      enable = true;
      credentialFile = "/nix/store/00000000000000000000000000000000-example/secret";
    };
  };

  lldapReconcileRuntimePath = {
    nixiam.lldapReconcile = {
      enable = true;
      credentialFile = "/run/secrets/example-lldap-reconcile-admin";
    };
  };
}
