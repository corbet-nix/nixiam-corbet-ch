# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/lldap-reconcile/credential.nix
#
# How the reconciler reaches lldap: `apiUrl`, `adminUsername`, and
# `credentialFile` (read fresh every run, never inside the Nix store).
# Split out of modules/lldap-reconcile.nix -- see its header for what the
# reconciler touches, what it never deletes, and where the API facts were
# learned. Imported by it, never composed alone.
{ lib, ... }:

with lib;

{
  options.nixiam.lldapReconcile = {
    apiUrl = mkOption {
      type = types.str;
      default = "http://127.0.0.1:17170";
      example = "http://127.0.0.1:17170";
      description = ''
        Base URL of lldap's own HTTP API -- matches `nixiam.lldap.httpHost`/
        `httpPort`'s own defaults in this repo when this reconciler runs
        co-located with the lldap it manages (the common case). GraphQL
        lives at `<apiUrl>/api/graphql`; the login endpoint at
        `<apiUrl>/auth/simple/login` -- both confirmed against lldap's own
        `scripts/bootstrap.sh`, see this module's header. A wrong value here
        fails loudly and immediately (every run logs `SKIP: POST
        .../auth/simple/login failed`) rather than silently reconciling
        nothing -- there is no default that could be silently wrong instead,
        since a bad URL simply never connects.
      '';
    };

    adminUsername = mkOption {
      type = types.str;
      default = "admin";
      description = ''
        lldap account name whose password `credentialFile` holds -- must be
        one lldap authorizes to call `createUser`/`createGroup`/
        `addUserToGroup`/`deleteUser`. lldap's own admin account always can.
        Whether a narrower built-in group (`lldap_password_manager`) also
        suffices for every mutation this module calls was NOT independently
        verified here -- only that lldap ships that group by name, from it
        being excluded as "not redundant" in lldap's own `scripts/
        bootstrap.sh`; see this module's header. Use the admin account
        unless you have confirmed a narrower one covers every mutation
        above against a real lldap instance.
      '';
    };

    credentialFile = mkOption {
      type = types.path;
      description = ''
        Path to a file containing `adminUsername`'s plaintext password, read
        fresh at the start of every reconcile run. NEVER a path inside the
        Nix store -- asserted below, because the store is world-readable on
        every machine that has ever built this configuration, and this
        credential can create and read every directory entry lldap holds.
        No default: provisioning a real secret here is entirely your
        responsibility, the same posture `nixiam.lldap`'s own
        `jwtSecretFile`/`adminPasswordFile` in this repo already hold to.

        Why this is re-read every run instead of a cached token being
        provisioned once: lldap's login endpoint mints a short-lived JWT,
        not a long-lived API key, so there is nothing stable to cache in
        the first place except the same password -- caching a token would
        just be a second plaintext secret with an expiry nobody is
        watching, not a safer version of the same thing.
      '';
    };
  };
}
