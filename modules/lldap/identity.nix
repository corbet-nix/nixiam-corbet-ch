# SPDX-License-Identifier: MIT OR Apache-2.0
# modules/lldap/identity.nix
#
# `nixiam.lldap.domain` (convenience default source) and the directory-identity
# options derived from it (`baseDn`, `adminUser`, `adminEmail`).
# Split out of modules/lldap.nix -- see its header for the server-vs-data
# boundary, the LDAP-attribute note, and the deviation list. Imported by it,
# never composed alone.
{ config, lib, ... }:

with lib;

let
  cfg = config.nixiam.lldap;

  # Shared by `baseDn`'s default and (indirectly, via `domain`) `adminEmail`'s.
  # Not shared code with any other module in this repo -- there is no shared
  # `modules/core.nix` here (unlike nixnet's core+providers shape). This
  # repo's sibling module, pocket-id.nix, does NOT consume `baseDn` at all,
  # even though it ultimately talks to this same directory -- its LDAP-sync
  # wiring (bind DN, base DN, filters, attribute mapping) is entirely
  # out-of-band runtime state in pocket-id's own database (see
  # pocket-id.nix's header). If a future module DOES need to share this
  # value at eval time (a different SSO/directory client with a genuinely
  # Nix-declarable LDAP config), a small shared module (mirroring nixnet's
  # `core.nix`) is the right place for `domain`/`baseDn` to live at that
  # point, so the two option sets share one location instead of agreeing by
  # convention. Not done here because no such consumer exists in this repo
  # yet.
  domainToBaseDn = domain: concatMapStringsSep "," (p: "dc=${p}") (splitString "." domain);

in
{
  options.nixiam.lldap = {
    domain = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "example.com";
      description = ''
        Organization domain this directory serves. lldap itself has
        no concept of "domain" at all -- only a base DN and a set of
        attribute values -- so this option exists purely as a convenience
        default source for `baseDn` and `adminEmail` below, for the common
        case where a deployment's base DN and admin address both mirror
        its organization domain (`"example.com"` -> `"dc=example,dc=com"`
        and `"admin@example.com"`). If yours don't, or you would rather
        not derive anything from a single value, leave this unset and set
        `baseDn`/`adminEmail` explicitly instead -- this option then goes
        unused.
      '';
    };

    baseDn = mkOption {
      type = types.str;
      default =
        if cfg.domain == null then
          throw ''
            nixiam.lldap.baseDn has no default because
            nixiam.lldap.domain is not set. Either set `domain`
            (e.g. "example.com") so a base DN can be derived from it, or
            set `baseDn` explicitly (e.g. "dc=example,dc=com").
          ''
        else
          domainToBaseDn cfg.domain;
      description = ''
        LDAP base DN, e.g. `"dc=example,dc=com"`. Defaults to a derivation
        from `domain` (splitting it on `.` into `dc=` components), but is
        deliberately overridable on its own -- not every deployment's base
        DN mirrors its organization domain. Any other module in your
        configuration that talks to this directory (a mail server's LDAP
        directory client, an OIDC/SSO provider's LDAP sync) needs to agree
        on this exact value; if you run more than one such consumer, set
        this once and have the others reference
        `config.nixiam.lldap.baseDn` rather than repeating the
        literal string, so the two can never silently drift apart. Note
        that pocket-id.nix in this same repo is NOT such a consumer at
        eval time -- its own LDAP-sync base DN is entered by hand into
        pocket-id's admin UI, not read from this option (see that
        module's header).
      '';
    };

    adminUser = mkOption {
      type = types.str;
      default = "admin";
      description = ''
        `ldap_user_dn`: the username component of lldap's own admin
        account, relative to `baseDn`. This is the identity lldap itself
        authenticates as for its own admin UI/API and the one every other
        service's LDAP bind DN is built from -- it is not a general user
        provisioning mechanism (see the module header's non-goal note).
      '';
    };

    adminEmail = mkOption {
      type = types.str;
      default =
        if cfg.domain == null then
          throw ''
            nixiam.lldap.adminEmail has no default because
            nixiam.lldap.domain is not set. Either set `domain`
            (e.g. "example.com"), or set `adminEmail` explicitly.
          ''
        else
          "admin@${cfg.domain}";
      description = "`ldap_user_email`: the email address recorded against the admin account above.";
    };
  };
}
