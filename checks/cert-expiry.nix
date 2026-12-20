# SPDX-License-Identifier: MIT OR Apache-2.0
# checks/cert-expiry.nix
#
# Fixture check exercising lib/cert-expiry.nix with synthetic decoy rows covering both
# `gate` (not expiring within warn_days so `check` passes) and `notify` (with `record`),
# plus the `negative` derivation across both classes and an invalid class.
{ pkgs, lib }:
let
  c = import ../lib/cert-expiry.nix {
    inherit pkgs lib;
    # Fixed timestamp: 2025-12-20T00:00:00Z
    now = 1766188800;
    rows = [
      {
        name = "synthetic-gate-cert";
        class = "gate";
        what = "synthetic decoy gate row";
        not_after = "2026-06-01";
        warn_days = 30;
      }
      {
        name = "synthetic-notify-token";
        class = "notify";
        record = "docs/synthetic-token-renewal.md";
        what = "synthetic decoy notify row";
        not_after = "2026-06-01";
        warn_days = 30;
      }
    ];
  };
in
pkgs.linkFarm "cert-expiry" {
  inherit (c) check negative;
}
