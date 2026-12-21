# nixiam

<!-- ccid:security:begin (rendered by ccid render; do not edit by hand) -->
**Security and dependencies:** watched by Renovate (with OSV vulnerability alerts); an update is merged only when its tests pass. See the [security policy](SECURITY.md).
<!-- ccid:security:end -->

## What this repository provides

`nixiam` is one repository in a family of `nix*` repositories that each own one concern of a
NixOS fleet. It provides identity, access and credential infrastructure as NixOS modules under
one `nixiam.*` option namespace:

- an LDAP directory (`lldap`) and an OIDC/SSO provider (`pocket-id`) in front of it;
- a self-hosted, Bitwarden-compatible password vault (`vaultwarden`), with `pocket-id` usable as
  an optional SSO front door;
- a cross-host POSIX uid/gid registry (`posix`) that also generates the Kubernetes
  `securityContext` each identity implies;
- a declarative human identity registry (`users`) and a timer-driven reconciler
  (`lldap-reconcile`) that projects it into a running `lldap` directory;
- a baseline package policy (`packages`) for the tools used around this infrastructure.
- the OpenBao server and `bao`, the upstream release fetched by version and checksum (`packages.<system>.openbao`);
- the static declarative LLDAP applier (`lldapdecl`), fetched by version and checksum from `corbet-infra/chqu` (`packages.x86_64-linux.lldapdecl`);
- a certificate and credential expiry checker (`lib.certExpiry`);
- a minimal non-root OCI image builder (`lib.baoLeafImage`) for jobs that request or renew TLS leaf certificates from an OpenBao PKI mount;
- internal CA root trust installation (`nixosModules."ca-trust"`, `systemManagerModules."ca-trust"`) for NixOS (`security.pki.certificateFiles`) and Arch/system-manager (`p11-kit` trust-source anchors);
- SSH authorized_keys convergence (`systemManagerModules."authorized-keys"`) for Arch/system-manager via systemd-tmpfiles `f+` rules.

The POSIX registry is pure data: it declares numbers and derives a `securityContext`, but starts
no service, creates no Unix account and takes no `pkgs` argument. `users` follows the same
discipline. The services (`lldap`, `pocket-id`, `vaultwarden`) and the reconciler are NixOS-only.
The flake description and the module headers describe this repository as the successor to
`nixid`, with the standalone `nixposix` registry folded back in as `nixiam.posix.*`.

## Public schema, private registry

This repository owns the option schema, validation, the derived `podSecurity` shape and the
reconciliation mechanism. The names, people, email addresses, group memberships, uid/gid
assignments, domains and endpoints of a real deployment belong in that deployment's private
infrastructure repository. Examples and checks here use invented names and numbers only.

## Layout

```text
nixiam/
  flake.nix
  modules/
    lldap.nix                    # entrypoint: service wiring, interface check, static user
    lldap/
      identity.nix               # domain, baseDn, adminUser, adminEmail
      network.nix                # ldapHost/ldapPort, httpHost/httpPort, exposeOnInterfaces
      server.nix                 # package, secret paths, uid/gid, state, dependsOnUnits
    pocket-id.nix                # OIDC/SSO provider process
    vaultwarden.nix              # password vault, optional pocket-id SSO
    posix.nix                    # entrypoint: enable/domain plus cross-table assertions
    posix/
      identities.nix             # identities, identityRange
      groups.nix                 # groups, deviceGroups, deviceGroupRange, allGroups
      podsecurity.nix            # podSecurity (generated securityContext)
    posix-applied.nix            # compares the registry with users.users/users.groups
    users.nix                    # human identity registry; standalone lldap groups
    lldap-reconcile.nix          # entrypoint: model rendering, script, units
    lldap-reconcile/
      credential.nix             # apiUrl, adminUsername, credentialFile
      schedule.nix               # dependsOnUnits, onBootSec, interval
    packages.nix                 # backend-neutral baseline package policy
    packages.nixos.nix           # NixOS backend
    packages.arch.nix            # system-manager/Arch backend
    ca-trust.nix                 # shared option schema: nixiam.caTrust
    ca-trust.nixos.nix           # NixOS backend: nixosModules."ca-trust"
    ca-trust.arch.nix            # Arch/system-manager backend: systemManagerModules."ca-trust"
    authorized-keys.arch.nix     # Arch/system-manager backend: systemManagerModules."authorized-keys"
  pkgs/
    openbao/                     # package.nix: the OpenBao upstream release, fetched by version and checksum
    lldapdecl/                   # package.nix: the declarative LLDAP applier from corbet-infra/chqu, static musl binary fetched by version and checksum
  lib/
    cert-expiry.nix              # certificate and credential expiry checker
    bao-leaf-image.nix           # minimal non-root OpenBao PKI leaf-certificate OCI image builder
  checks/
    default.nix                  # modules-evaluate and eval-tests
    cert-expiry.nix              # fixture checks for lib.certExpiry
    bao-leaf-image.nix           # eval-time checks for lib.baoLeafImage
    ca-trust.nix                 # eval-time checks for nixiam.caTrust
    authorized-keys.nix          # eval-time checks for nixiam.authorizedKeys
    fixtures.nix                 # shared fixtures
    eval-helpers.nix             # shared evaluation helpers
    posix-purity.nix
    module-assertions.nix
    podsecurity.nix
    backend-parity.nix
    examples.nix
    users-registry.nix
    lldap-reconcile.nix
  examples/
    host/configuration.nix
    posix-registry/configuration.nix
    users-registry/configuration.nix
  experiments/
    README.md
    mock-lldap.py
    lldap-reconcile-harness.nix
    run-lldap-reconcile-proof.sh
  studies/README.md
```

## Flake outputs

| Output | Value |
|---|---|
| `nixosModules.lldap` | `modules/lldap.nix` |
| `nixosModules."pocket-id"` | `modules/pocket-id.nix` |
| `nixosModules.vaultwarden` | `modules/vaultwarden.nix` |
| `nixosModules.posix` | `modules/posix.nix` |
| `nixosModules."posix-applied"` | `modules/posix-applied.nix` |
| `nixosModules.users` | `modules/users.nix` |
| `nixosModules."lldap-reconcile"` | `modules/lldap-reconcile.nix` |
| `nixosModules.packages` | `modules/packages.nixos.nix` |
| `nixosModules."ca-trust"` | `modules/ca-trust.nixos.nix` |
| `systemManagerModules.posix` | `modules/posix.nix` |
| `systemManagerModules.default` | `modules/posix.nix` |
| `systemManagerModules.packages` | `modules/packages.arch.nix` |
| `systemManagerModules."ca-trust"` | `modules/ca-trust.arch.nix` |
| `systemManagerModules."authorized-keys"` | `modules/authorized-keys.arch.nix` |
| `darwinModules.posix` | `modules/posix.nix` |
| `darwinModules.default` | `modules/posix.nix` |
| `packages.<system>.openbao` | `pkgs/openbao/`: the OpenBao server and `bao`, the upstream release (static, web UI inside), fetched by version and checksum; nothing is compiled |
| `packages.x86_64-linux.lldapdecl` | `pkgs/lldapdecl/`: the declarative LLDAP applier from `corbet-infra/chqu`, static musl binary fetched by version and checksum; nothing is compiled |
| `lib.certExpiry` | `lib/cert-expiry.nix`: certificate and credential expiry checker |
| `lib.baoLeafImage` | `lib/bao-leaf-image.nix`: minimal non-root OCI image builder for OpenBao PKI leaf-certificate jobs |
| `checks.<system>.modules-evaluate` | full NixOS evaluation of every exported module |
| `checks.<system>.eval-tests` | evaluation-time test groups |
| `checks.<system>.cert-expiry` | fixture checks for `lib.certExpiry` |
| `checks.<system>.bao-leaf-image` | eval-time checks for `lib.baoLeafImage` |
| `formatter.<system>` | `nixfmt-rfc-style` |

The supported systems are `x86_64-linux` and `aarch64-linux`. The flake has no
`homeManagerModules` output.

`modules/posix.nix` is the only module exported to all three module systems, because it uses
only `options` and `config.assertions`. `modules/users.nix` is pure data too, but is exported
only as a NixOS module; its sole consumer in this repository, `lldap-reconcile`, is NixOS-only.

## Usage

```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.nixiam.url = "git+https://git.corbet.ch/corbet-nix/nixiam-corbet-ch.git";

  outputs = { self, nixpkgs, nixiam }: {
    nixosConfigurations.host-a = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        nixiam.nixosModules.lldap
        nixiam.nixosModules."pocket-id"
        nixiam.nixosModules.posix
        nixiam.nixosModules.users
        nixiam.nixosModules."lldap-reconcile"

        ({ ... }: {
          nixiam.lldap = {
            enable = true;
            domain = "example.org";
            jwtSecretFile = "/run/secrets/lldap-jwt";
            adminPasswordFile = "/run/secrets/lldap-admin";
            keySeedEnvFile = "/run/secrets/lldap-key-seed";
          };

          nixiam.pocketId = {
            enable = true;
            publicUrl = "https://id.example.org";
            encryptionKeyFile = "/run/secrets/pocket-id-encryption-key";
          };

          nixiam.posix = {
            enable = true;
            domain = "example.org";
            identities.example-service.uid = 3000;
            groups.shared-readers.gid = 3100;
            deviceGroups.video = 401;
          };

          nixiam.users.example-user = {
            posixIdentity = "example-service";
            displayName = "Example User";
            email = "example-user@example.org";
            groups = [ "admins" ];
          };

          nixiam.lldapReconcile = {
            enable = true;
            credentialFile = "/run/secrets/lldap-reconcile-admin";
          };
        })
      ];
    };
  };
}
```

Notes on the example:

- The directory's three secret paths have no defaults; `domain` supplies the defaults for
  `baseDn` and `adminEmail`.
- `pocket-id`'s LDAP-sync wiring (bind DN, bind password, search base and filter, attribute
  mapping) is configured through `pocket-id`'s own admin UI/API and stored encrypted in its own
  database. No option in this repository configures it.
- Importing `nixiam.nixosModules.packages` additionally installs the baseline packages into
  `environment.systemPackages`; that module has no `enable` option.
- Composing `nixiam.nixosModules."posix-applied"` adds `nixiam.posix.governs`, which names the
  registry entries whose numbers this host's `users.users`/`users.groups` must match.

Vaultwarden, with `pocket-id` as an optional SSO front door:

```nix
{
  imports = [ inputs.nixiam.nixosModules.vaultwarden ];

  nixiam.vaultwarden = {
    enable = true;
    publicUrl = "https://vault.example.org";
    environmentFile = "/run/secrets/vaultwarden-env";
    sso = {
      enable = true;
      authority = "https://id.example.org";
    };
  };
}
```

A system-manager or nix-darwin host that needs only the POSIX registry:

```nix
{
  imports = [ inputs.nixiam.systemManagerModules.posix ];
  # or: imports = [ inputs.nixiam.darwinModules.posix ];

  nixiam.posix = {
    enable = true;
    domain = "example.org";
    identities.example-service.uid = 3000;
  };
}
```

## Relation to sibling `nix*` repositories

- This flake takes `nixpkgs` (`nixos-unstable`) and `system-manager`
  (`github:numtide/system-manager`, with `nixpkgs` following this flake's `nixpkgs`) as inputs.
  `system-manager` is used by `checks` only, for the NixOS-versus-system-manager parity tests.
- `nixlxc` and `nixstorage` list this repository as a flake input.
- `modules/packages.arch.nix` publishes the baseline as `nixarch.packages.pacman` and
  `nixarch.packages.aur`, so that backend is meant to be composed with the `nixarch` module that
  declares those options.
- The module comments in `modules/posix/groups.nix` and `modules/posix-applied.nix` describe
  `nixstorage`'s reconciler and `nixmail`'s stalwart module as consumers of the registry (the
  reconciler acts on the registry's uids; the stalwart module resolves group names through
  `nixiam.posix.allGroups`).

## Options

### `nixiam.lldap` (`modules/lldap.nix`, `modules/lldap/{identity,network,server}.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.lldap.enable` | bool | `false` | Enable the lldap LDAP directory service. |
| `nixiam.lldap.package` | package | `pkgs.lldap` | lldap package; pin it to the version that last wrote an existing database. |
| `nixiam.lldap.domain` | null or str | `null` | Convenience source for `baseDn` and `adminEmail`. |
| `nixiam.lldap.baseDn` | str | derived from `domain` as `dc=` components; evaluation fails if `domain` is `null` | LDAP base DN. |
| `nixiam.lldap.adminUser` | str | `"admin"` | Username component of lldap's admin account. |
| `nixiam.lldap.adminEmail` | str | `"admin@<domain>"`; evaluation fails if `domain` is `null` | Email recorded for the admin account. |
| `nixiam.lldap.ldapHost` | str | `"127.0.0.1"` | Address the LDAP listener binds. |
| `nixiam.lldap.ldapPort` | port | `389` | LDAP listen port. |
| `nixiam.lldap.httpHost` | str | `"127.0.0.1"` | Address the admin UI and REST API bind. |
| `nixiam.lldap.httpPort` | port | `17170` | Admin UI and REST API port. |
| `nixiam.lldap.exposeOnInterfaces` | list of str | `[ ]` | Interfaces on which the firewall opens `ldapPort`; checked at boot. |
| `nixiam.lldap.jwtSecretFile` | path | none (required) | File holding the JWT signing secret. |
| `nixiam.lldap.adminPasswordFile` | path | none (required) | File holding the admin password, read at first start. |
| `nixiam.lldap.keySeedEnvFile` | path | none (required) | EnvironmentFile containing `LLDAP_KEY_SEED=<seed>`. |
| `nixiam.lldap.uid` | null or int | `null` | Fixed uid for the static lldap user. |
| `nixiam.lldap.gid` | null or int | `null` | Fixed gid for the static lldap group. |
| `nixiam.lldap.databaseUrl` | str | `"sqlite:///var/lib/lldap/users.db?mode=rwc"` | lldap database connection string. |
| `nixiam.lldap.stateDir` | path | `"/var/lib/lldap"` | Directory for the database and other state. |
| `nixiam.lldap.stateDirIsBindMount` | bool | `false` | Treat `stateDir` as a pre-existing bind mount rather than a directory systemd creates. |
| `nixiam.lldap.dependsOnUnits` | list of str | `[ ]` | Units added to the service's `after` and `requires`. |

### `nixiam.pocketId` (`modules/pocket-id.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.pocketId.enable` | bool | `false` | Enable the pocket-id OIDC/SSO provider. |
| `nixiam.pocketId.package` | package | `pkgs.pocket-id` | pocket-id package. |
| `nixiam.pocketId.publicUrl` | str | none (required) | Externally visible URL; also the OIDC issuer identifier. |
| `nixiam.pocketId.trustProxy` | bool | `true` | Whether pocket-id trusts a reverse proxy in front of it. |
| `nixiam.pocketId.httpHost` | str | `"127.0.0.1"` | Address the HTTP listener binds. |
| `nixiam.pocketId.httpPort` | port | `1411` | HTTP listen port. |
| `nixiam.pocketId.dataDir` | path | `"/var/lib/pocket-id"` | Directory for the database and other state. |
| `nixiam.pocketId.encryptionKeyFile` | path | none (required) | File holding `ENCRYPTION_KEY`, the key protecting stored secrets. |
| `nixiam.pocketId.uid` | null or int | `null` | Fixed uid for the pocket-id system user. |
| `nixiam.pocketId.gid` | null or int | `null` | Fixed gid for the pocket-id system group. |

The module also installs an `ExecStartPre` step that moves a legacy v1 database
(`<dataDir>/pocket-id.db`) to the v2 path (`<dataDir>/data/pocket-id.db`) when, and only when,
the v2 file does not already exist.

### `nixiam.vaultwarden` (`modules/vaultwarden.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.vaultwarden.enable` | bool | `false` | Enable the vaultwarden password vault. |
| `nixiam.vaultwarden.package` | package | `pkgs.vaultwarden` | vaultwarden package. |
| `nixiam.vaultwarden.publicUrl` | str | none (required) | Externally visible URL (`DOMAIN`). |
| `nixiam.vaultwarden.listenAddress` | str | `"127.0.0.1"` | Address the HTTP listener binds (`ROCKET_ADDRESS`). |
| `nixiam.vaultwarden.listenPort` | port | `8222` | HTTP listen port (`ROCKET_PORT`). |
| `nixiam.vaultwarden.dbBackend` | enum: `"sqlite"`, `"mysql"`, `"postgresql"` | `"sqlite"` | Database backend. |
| `nixiam.vaultwarden.environmentFile` | path | none (required) | `KEY=VALUE` EnvironmentFile, at minimum holding `ADMIN_TOKEN`. |
| `nixiam.vaultwarden.sso.enable` | bool | `false` | Enable SSO login through pocket-id, alongside the master password. |
| `nixiam.vaultwarden.sso.authority` | str | none (required when `sso.enable` is true) | Pocket-id OIDC issuer URL (`SSO_AUTHORITY`). |
| `nixiam.vaultwarden.sso.onlySso` | bool | `false` | Disable the master-password login path (`SSO_ONLY`). |
| `nixiam.vaultwarden.sso.signupsMatchEmail` | bool | `true` | Match an SSO-provisioned account to an existing local account by email. |
| `nixiam.vaultwarden.signupsAllowed` | bool | value of `nixiam.vaultwarden.sso.enable` | Allow local account signups (`SIGNUPS_ALLOWED`). |
| `nixiam.vaultwarden.allowPasswordHints` | bool | `false` | Allow password hints (`PASSWORD_HINTS_ALLOWED` and `SHOW_PASSWORD_HINT`). |
| `nixiam.vaultwarden.webVaultEnabled` | bool | `true` | Serve the web vault (`WEB_VAULT_ENABLED`). |
| `nixiam.vaultwarden.ipHeader` | null or str | `null` | Header carrying the client address (`IP_HEADER`); upstream default otherwise. |
| `nixiam.vaultwarden.uid` | null or int | `null` | Fixed uid for the vaultwarden system user. |
| `nixiam.vaultwarden.gid` | null or int | `null` | Fixed gid for the vaultwarden system group. |

### `nixiam.posix` (`modules/posix.nix`, `modules/posix/{identities,groups,podsecurity}.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.posix.enable` | bool | `false` | Enable the POSIX identity registry. |
| `nixiam.posix.domain` | str | `""` | Shared identity domain; must be non-empty when `enable` is true. |
| `nixiam.posix.identities` | attrs of submodule | `{ }` | Per-identity uid/gid table. |
| `nixiam.posix.identityRange` | submodule | `{ lower = 3000; upper = 3999; }` | Band that chosen identity numbers must fall inside. |
| `nixiam.posix.identityRange.lower` | positive int | `3000` | Lower bound of the identity band. |
| `nixiam.posix.identityRange.upper` | positive int | `3999` | Upper bound of the identity band. |
| `nixiam.posix.groups` | attrs of submodule | `{ }` | Cross-host shared groups, independent of any one identity. |
| `nixiam.posix.deviceGroups` | attrs of int | `{ }` | Platform-named device/session/admin groups, in a low band. |
| `nixiam.posix.deviceGroupRange` | submodule | `{ lower = 400; upper = 499; }` | Band that `deviceGroups` numbers must fall inside. |
| `nixiam.posix.deviceGroupRange.lower` | positive int | `400` | Lower bound of the device-group band. |
| `nixiam.posix.deviceGroupRange.upper` | positive int | `499` | Upper bound of the device-group band. |
| `nixiam.posix.allGroups` | attrs of int, read-only | `deviceGroups // mapAttrs (_: g: g.gid) groups` | Every declared group name mapped to its gid. |
| `nixiam.posix.podSecurity` | attrs of submodule, read-only | derived from `identities` | Generated Kubernetes `securityContext` per identity. |

`identities.<name>`:

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.posix.identities.<name>.uid` | int | none (required) | Authoritative uid for the identity. |
| `nixiam.posix.identities.<name>.encountered` | null or str | `null` | Reason the number was encountered rather than chosen; exempts the identity from `identityRange`. |
| `nixiam.posix.identities.<name>.gid` | null or int | `null` | Primary gid; `null` means a User Private Group equal to `uid`. |
| `nixiam.posix.identities.<name>.variant` | enum: `"native"`, `"puid"` | `"native"` | How the image reaches its running uid. |
| `nixiam.posix.identities.<name>.netBind` | bool | `false` | Grant `CAP_NET_BIND_SERVICE` in the generated native `securityContext`. |
| `nixiam.posix.identities.<name>.roRootfs` | bool | `false` | Set `readOnlyRootFilesystem` in the generated native `securityContext`. |
| `nixiam.posix.identities.<name>.reconcile` | bool | `true` | Whether an external reconciler may apply ownership for this identity. |

`groups.<name>`:

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.posix.groups.<name>.gid` | int | none (required) | Authoritative gid for the shared group. |
| `nixiam.posix.groups.<name>.encountered` | null or str | `null` | Reason the gid was encountered rather than chosen; exempts the group from `identityRange`. |

`podSecurity.<name>`:

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.posix.podSecurity.<name>.pod` | attrs | derived | Fields for the Pod's `spec.securityContext`. |
| `nixiam.posix.podSecurity.<name>.container` | attrs | derived | Fields for the container's `securityContext`. |
| `nixiam.posix.podSecurity.<name>.env` | attrs of str | derived | Extra environment variables (`PUID`/`PGID` for `"puid"`; empty for `"native"`). |

When `nixiam.posix.enable` is true, assertions fail the build if `domain` is empty, if two
identities share a uid, if one gid is claimed by more than one declaration across `identities`,
`groups` and `deviceGroups` (after User Private Group resolution), or if a chosen number falls
outside `identityRange` or `deviceGroupRange` without an `encountered` reason. An `encountered`
reason changes range policy only; it does not bypass collision detection.

For the `"native"` variant, `podSecurity` sets `runAsNonRoot`, `runAsUser`, `runAsGroup`,
`fsGroup`, `seccompProfile.type = "RuntimeDefault"`, `allowPrivilegeEscalation = false`,
`capabilities.drop = [ "ALL" ]`, and optionally `readOnlyRootFilesystem` and
`capabilities.add = [ "NET_BIND_SERVICE" ]`. For `"puid"`, it sets only `pod.fsGroup`,
`container.allowPrivilegeEscalation = false`, and the `PUID`/`PGID` environment variables, so the
entrypoint can start as root and drop privilege itself.

### `nixiam.posix.governs` (`modules/posix-applied.nix`, `nixosModules."posix-applied"`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.posix.governs` | list of str | `[ ]` | Registry names whose numbers this host's accounts and groups must match. |

With this module composed, a name listed in `governs` that has no registry entry and system
account pair fails the build; a uid or gid mismatch between the registry and
`users.users`/`users.groups` fails the build; a registry name that matches a local account but is
not listed in `governs` produces a warning. The module is inert until a name is listed.

### `nixiam.users` and `nixiam.lldapGroups` (`modules/users.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.users` | attrs of submodule | `{ }` | Human identity registry, keyed by lldap username. |
| `nixiam.lldapGroups` | attrs of submodule | `{ }` | Groups that must exist in the directory even with no members. |
| `nixiam.lldapGroups.<name>.purpose` | null or str | `null` | Operator note describing what the group is for. |

`nixiam.users.<name>`:

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.users.<name>.enable` | bool | `true` | Whether the reconciler may create and converge this entry. |
| `nixiam.users.<name>.posixIdentity` | null or str | `null` | Name into `nixiam.posix.identities`, or `null` for an SSO-only identity. |
| `nixiam.users.<name>.kind` | enum: `"person"`, `"mailbox"` | `"person"` | Whether the entry is a human who logs in or a mailbox address. |
| `nixiam.users.<name>.groups` | list of str | `[ ]` | lldap group membership by display name; additive only. |
| `nixiam.users.<name>.displayName` | str | none (required) | lldap display name. |
| `nixiam.users.<name>.email` | str | none (required) | lldap email address. |
| `nixiam.users.<name>.acknowledgeRemoval` | null or str | `null` | Written reason authorising deletion, effective only when `enable` is `false`. |

A `posixIdentity` that does not resolve is a build failure only when `nixiam.posix` is imported
into the same configuration; without that module the reference is a silent no-op. Setting
`acknowledgeRemoval` while `enable` is `true` is a build failure.

### `nixiam.lldapReconcile` (`modules/lldap-reconcile.nix`, `modules/lldap-reconcile/{credential,schedule}.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.lldapReconcile.enable` | bool | `false` | Enable the lldap reconciler service and timer. |
| `nixiam.lldapReconcile.apiUrl` | str | `"http://127.0.0.1:17170"` | Base URL of lldap's HTTP API. |
| `nixiam.lldapReconcile.adminUsername` | str | `"admin"` | lldap account whose password `credentialFile` holds. |
| `nixiam.lldapReconcile.credentialFile` | path | none (required) | File holding the admin password; must not resolve inside the Nix store. |
| `nixiam.lldapReconcile.dependsOnUnits` | list of str | `[ ]` | Units added to the reconciler's `after` and `requires`. |
| `nixiam.lldapReconcile.onBootSec` | str | `"5min"` | Delay after boot before the first reconcile. |
| `nixiam.lldapReconcile.interval` | str | `"30min"` | Interval between reconciles (`OnUnitActiveSec`). |

The reconciler creates missing lldap users, missing groups and missing memberships. It never
removes an undeclared user or membership; undeclared state is reported as a `WARN` line and a
non-zero exit. The only deletion path is a user declared with `enable = false` and a set
`acknowledgeRemoval`.

### `nixiam.packages` (`modules/packages.nix`, used by both package backends)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.packages.baseline` | list of str | `[ "age" "bitwarden" "bitwarden-cli" "rbw" "sops" "sudo" ]` | Baseline package names before backend mapping. |
| `nixiam.packages.archPackages` | list of str, read-only | `lib.unique baseline` | pacman package names. |
| `nixiam.packages.aurPackages` | list of str, read-only | `[ ]` | AUR package names. |
| `nixiam.packages.nixosPackages` | list of str, read-only | `lib.unique (map nixosNameFor baseline)` | nixpkgs attribute names. |

`nixosNameFor` maps the baseline entry `bitwarden` to `bitwarden-desktop` for nixpkgs and leaves
the other names unchanged. `modules/packages.nixos.nix` installs the resolvable names into
`environment.systemPackages` and fails the build if any name is absent or throws when forced to
its `drvPath` (for example, a rename placeholder or an insecure dependency).
`modules/packages.arch.nix` writes `nixarch.packages.pacman` and `nixarch.packages.aur`.

### `nixiam.caTrust` (`modules/ca-trust.nix`, `modules/ca-trust.nixos.nix`, `modules/ca-trust.arch.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.caTrust.enable` | bool | `false` | Enable the installation of internal root CA certificates into the host trust store. |
| `nixiam.caTrust.anchors` | attrs of path | `{ }` | Map of logical anchor names to public PEM root certificate file paths. Names must match `[a-z0-9][a-z0-9._-]*` and contain no `..`. Each file must exist. |

When `nixiam.caTrust.enable` is `true`, the NixOS backend installs all declared certificates via `security.pki.certificateFiles`, while the system-manager/Arch backend installs each as a p11-kit trust anchor under `/etc/ca-certificates/trust-source/anchors/` and runs `update-ca-trust` on changes.

### `nixiam.authorizedKeys` (`modules/authorized-keys.arch.nix`)

| Option | Type | Default | Purpose |
|---|---|---|---|
| `nixiam.authorizedKeys.enable` | bool | `false` | Enable the systemd-tmpfiles f+ rule generation for `~/.ssh/authorized_keys`. |
| `nixiam.authorizedKeys.users.<name>.home` | str | none (required) | Absolute home directory path for the user. |
| `nixiam.authorizedKeys.users.<name>.group` | str | `<name>` | Owning group for the authorized_keys file. |
| `nixiam.authorizedKeys.users.<name>.mode` | str | `"0600"` | File mode for the authorized_keys file (OpenSSH requires `0600`). |
| `nixiam.authorizedKeys.users.<name>.keys` | list of str | `[ ]` | Full authorized_keys lines (public keys only), deduplicated. |

On system-manager/Arch, when `enable = true`, this module generates `f+` systemd-tmpfiles rules that create or truncate `~/.ssh/authorized_keys` for each declared user (for example `home = "/srv/example-user"`), so removing a key from the declaration revokes it on the next activation or boot. Private key grants stay outside this public repository.

## Checks and tests

All checks are evaluation-time. Nothing starts `lldap`, binds a port, performs an OIDC round
trip, or runs the reconciler script. The four `checks.<system>` outputs are:
- `cert-expiry` runs fixture checks for `lib.certExpiry`.
- `bao-leaf-image` verifies `lib.baoLeafImage` defaults, `name`/`tag` overrides, and clean derivation evaluation.

- `modules-evaluate` composes every value of `nixosModules` together with
  `examples/host/configuration.nix` in one NixOS evaluation and forces
  `system.build.toplevel.drvPath`; it does not build the system. A type error, a failed
  assertion or a missing required value fails it.
- `eval-tests` runs the following groups and throws if any check fails:

| Group | What it verifies |
|---|---|
| `posix-purity` | No file in the posix module (the entrypoint plus `modules/posix/*.nix`) binds a `pkgs` argument or, outside comments, contains `systemd.services` or `environment.systemPackages`; composing `nixosModules.posix` alone adds no units or packages relative to a bare system; three meta-tests prove the comparison catches a decoy module that does add them. |
| `module` | A disabled registry and a valid enabled registry build; a missing `domain`, duplicate uids, gid collisions, a chosen group outside the band, and an encountered group that still collides all fail; an encountered group outside the band builds; `allGroups` projects the structured group to its gid; `posix-applied` accepts a matching group and rejects a mismatched one. |
| `packages` | The default baseline builds on NixOS; an absent package and a present-but-throwing package both fail the build; `bitwarden` maps to `bitwarden-desktop` on NixOS and to `bitwarden` on Arch. |
| `podSecurity` | A `"native"` identity pins `runAsUser` and drops all capabilities; a `"puid"` identity sets `PUID`/`PGID` and never pins `runAsUser`. |
| `backend-parity` | The valid registry, missing domain, uid collision, gid collision, encountered group and out-of-band chosen group produce the same result through NixOS's `eval-config.nix` and system-manager's `makeSystemConfig`. |
| `example` | `examples/posix-registry/configuration.nix` evaluates. |
| `users-registry` | A disabled registry builds; a valid `posixIdentity` builds; a dangling `posixIdentity` fails when `nixiam.posix` is imported; the same unresolved reference builds when `nixiam.posix` is not imported; `enable = true` with `acknowledgeRemoval` fails; `examples/users-registry/configuration.nix` evaluates. |
| `lldap-reconcile` | A disabled reconciler builds; a `credentialFile` inside `/nix/store` fails; one outside the store builds. |
| `ca-trust` | Seven tests verifying NixOS and system-manager backends: disabled is noop on both; enabled adds correct files on NixOS and anchors on system-manager; missing files fail; invalid anchor names fail; triggers and service configuration are correct. |
| `authorized-keys` | Six tests verifying system-manager backend: disabled emits no rule; enabled emits correct f+ rule; keys are deduplicated; empty keys fail; embedded newlines fail; relative home paths fail. |

Run the checks locally with:

```sh
nix flake check
# both declared systems:
nix flake check --all-systems
```

CI runs the `verify` job from `.ci/ccid.toml` and `.ci/jobs.json` on a runner labelled `linux`,
using the `native` and `list` check selections, through `.forgejo/workflows/ci.yml` and
`.ci/run-cached.sh`. The `eval` selection is also declared in `.ci/ccid.toml` but is not part of
the `verify` job's selection.

`experiments/` contains runtime-only material that `nix flake check` does not run: a local mock
of lldap's HTTP API (`mock-lldap.py`), a harness that builds the real reconciler script against
it (`lldap-reconcile-harness.nix`), and a script that exercises idempotency and deletion refusal
(`run-lldap-reconcile-proof.sh`). `experiments/README.md` and `studies/README.md` describe those
experiments.

## Licence

Outbound licence is `MIT OR Apache-2.0`. See `LICENSE-MIT` and `LICENSE-APACHE`; every source file carries `SPDX-License-Identifier: MIT OR Apache-2.0`.
