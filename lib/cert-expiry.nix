# SPDX-License-Identifier: MIT OR Apache-2.0
# Certificate/credential expiry checker: evaluates every row by its `class` (default `gate`):
#  - `gate`:   fails when `not_after` is less than `warn_days` after `now` (things renewed automatically).
#  - `notify`: passes at every date, past the end too (a credential only the owner can renew by hand must not turn
#              CI red and stop every landing), and prints `NOTIFY <name> ends <date>: <n> days left` plus
#              `owner record: <record>` from `warn_days` before the end (an `ok` line otherwise).
# Any other `class` value fails the check. `now` is a Unix timestamp in seconds (e.g. flake commit time; pure builds
# have no clock).
# `negative` runs the same script per row: a gate row quiet at warn+1 days and refused at warn-1; a notify row quiet
# with no NOTIFY line at warn+1, passing with a NOTIFY line at warn-1, and passing 1 day after the end; and a row with
# an unknown class refused.
{
  pkgs,
  lib,
  now,
  rows,
  sourceLabel ? "cert-expiry",
  defaultRecord ? "cert-expiry-record",
}:
let
  rowsFile = pkgs.writeText "cert-expiry.json" (builtins.toJSON rows);
  # The same script the check runs, plus its negative variant on deliberately invalid rows (an unknown class): the script takes
  # the rows file as its second argument so the negative cases can feed it a doctored one (a fake row, an unknown-class row).
  script = pkgs.writeShellScript "cert-expiry-check" ''
    set -eu
    export PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.jq
      ]
    }
    now=$1
    rows_file=${rowsFile}
    if [ $# -ge 2 ]; then rows_file=$2; fi
    fail=0
    while read -r row; do
      name=$(jq -r .name <<<"$row"); end=$(jq -r .not_after <<<"$row"); warn=$(jq -r .warn_days <<<"$row")
      class=$(jq -r '.class // "gate"' <<<"$row")
      case "$class" in
        gate|notify) ;;
        *) echo "$name has class \"$class\" in ${sourceLabel}: only gate and notify are allowed." >&2; fail=1; continue ;;
      esac
      left=$(( ( $(date -u -d "$end 00:00:00" +%s) - now ) / 86400 ))
      if [ "$class" = notify ]; then
        if [ "$left" -lt "$warn" ]; then
          echo "NOTIFY $name ends $end: $left days left"
          record=$(jq -r '.record // empty' <<<"$row")
          [ -z "$record" ] || echo "owner record: $record"
        else
          echo "ok   $name ends $end ($left days after this commit)"
        fi
      elif [ "$left" -lt "$warn" ]; then
        echo "$name ends $end: $left days after this commit, less than the $warn days of warning. Renew it (${sourceLabel} says how)." >&2
        fail=1
      else
        echo "ok   $name ends $end ($left days after this commit)"
      fi
    done < <(jq -c '.[]' "$rows_file")
    exit $fail
  '';
  # A decoy row of each class mirroring the real row's dates, so the negative cases test both classes whatever the real
  # rows are (an all-notify file would leave the gate cases without a row) at the same end and warning the cases step from.
  fakeFor = r: class: [
    {
      name = "cert-expiry-negative-${class}";
      inherit class;
      record = r.record or defaultRecord;
      what = "decoy";
      not_after = r.not_after;
      warn_days = r.warn_days;
    }
  ];
  fakeFileFor =
    r: class: pkgs.writeText "cert-expiry-negative-${class}.json" (builtins.toJSON (fakeFor r class));
  badClassFile = pkgs.writeText "cert-expiry-negative-badclass.json" (
    builtins.toJSON [
      {
        name = "cert-expiry-negative-badclass";
        class = "pager";
        record = defaultRecord;
        what = "decoy";
        not_after = "2999-01-01";
        warn_days = 30;
      }
    ]
  );
  check = pkgs.runCommand "cert-expiry" { } ''
    [ ${toString now} -gt 1700000000 ] || { echo "the flake has no commit time (a dirty tree?)" >&2; exit 1; }
    ${script} ${toString now} && touch $out
  '';
  negative = pkgs.runCommand "cert-expiry-negative" { } ''
    fail=0
    ${lib.concatMapStrings (r: ''
      end=$(date -u -d "${r.not_after} 00:00:00" +%s)
      ${
        if (r.class or "gate") == "notify" then
          ''
            rc=0; ${script} $(( end - (${toString (r.warn_days + 1)}) * 86400 )) "${fakeFileFor r "notify"}" >notify-quiet.out 2>&1 || rc=$?
            if [ "''${rc:-0}" -ne 0 ] || grep -q '^NOTIFY ' notify-quiet.out; then echo "FAIL cert-expiry-negative-notify: the quiet case (warn+1) failed or printed NOTIFY" >&2; cat notify-quiet.out >&2; fail=1; else echo "ok   cert-expiry-negative-notify: quiet and no NOTIFY line ${toString (r.warn_days + 1)} days before the end"; fi
            rc=0; ${script} $(( end - (${toString (r.warn_days - 1)}) * 86400 )) "${fakeFileFor r "notify"}" >notify-warn.out 2>&1 || rc=$?
            if [ "''${rc:-0}" -ne 0 ] || ! grep -q "^NOTIFY cert-expiry-negative-notify ends ${r.not_after}: " notify-warn.out || ! grep -qx "owner record: ${
              toString (r.record or defaultRecord)
            }" notify-warn.out; then echo "FAIL cert-expiry-negative-notify: the warn-1 case did not pass with a NOTIFY and owner record line" >&2; cat notify-warn.out >&2; fail=1; else echo "ok   cert-expiry-negative-notify: passes with a NOTIFY line ${toString (r.warn_days - 1)} days before the end"; fi
            rc=0; ${script} $(( end + 86400 )) "${fakeFileFor r "notify"}" >notify-past.out 2>&1 || rc=$?
            if [ "''${rc:-0}" -ne 0 ] || ! grep -q '^NOTIFY ' notify-past.out; then echo "FAIL cert-expiry-negative-notify: the past-the-end case failed" >&2; cat notify-past.out >&2; fail=1; else echo "ok   cert-expiry-negative-notify: passes 1 day after the end"; fi
          ''
        else
          ''
            rc=0; ${script} $(( end - (${toString (r.warn_days + 1)}) * 86400 )) "${fakeFileFor r "gate"}" >/dev/null 2>&1 || rc=$?
            if [ "''${rc:-0}" -ne 0 ]; then echo "FAIL cert-expiry-negative-gate: quiet case failed" >&2; fail=1; else echo "ok   cert-expiry-negative-gate: ${toString (r.warn_days + 1)} days before the end is quiet"; fi
            rc=0; ${script} $(( end - (${toString (r.warn_days - 1)}) * 86400 )) "${fakeFileFor r "gate"}" >/dev/null 2>&1 || rc=$?
            if [ "''${rc:-0}" -eq 0 ]; then echo "FAIL cert-expiry-negative-gate: ${toString (r.warn_days - 1)} days before the end was not refused" >&2; fail=1; else echo "ok   cert-expiry-negative-gate: ${toString (r.warn_days - 1)} days before the end is refused"; fi
          ''
      }
    '') rows}
    # an unknown class fails the build (the row carries a date far away, so only the class can refuse it)
    end=$(date -u -d "2999-01-01 00:00:00" +%s)
    rc=0; ${script} $(( end - 86400 )) "${badClassFile}" >/dev/null 2>&1 || rc=$?
    if [ "''${rc:-0}" -eq 0 ]; then echo "FAIL cert-expiry-negative-badclass: an unknown class was accepted" >&2; fail=1; else echo "ok   cert-expiry-negative-badclass: an unknown class is refused"; fi
    [ "$fail" = 0 ] && touch $out || exit 1
  '';
in
{
  inherit check negative script;
}
