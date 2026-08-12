#!/usr/bin/env python3
"""
verify_clock.py - correctness test for the DST / session arithmetic in
MQL5/Include/Apex/Clock.mqh.

The functions below are LINE-FOR-LINE ports of the MQL implementations
(NthDowUtc, LastDowUtc, IsDstAtUtc, ZoneWindowUtc, InMinuteWindow). They are
then checked against the IANA timezone database (zoneinfo) as ground truth for
every day of a multi-year span.

Why bother: the single most common silent bug in session-filtered EAs is a
session window that drifts by an hour twice a year, or an overlap window that
is wrong for the ~3 weeks in March when the US has switched to DST but the EU
has not. A unit test is the only way to know the arithmetic is right, because
in a backtest a one-hour drift just looks like slightly different results.

Run:  python3 tools/verify_clock.py
"""

from __future__ import annotations

import calendar
import sys
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

SECONDS_PER_DAY = 86400

# ---------------------------------------------------------------------------
# Ports of the MQL5 helpers
# ---------------------------------------------------------------------------


def nth_dow_utc(year: int, month: int, dow: int, nth: int) -> datetime:
    """UTC midnight of the Nth given weekday of a month. dow: 0=Sunday."""
    first = datetime(year, month, 1, tzinfo=timezone.utc)
    # MQL day_of_week: 0=Sunday. Python weekday(): 0=Monday -> convert.
    f_dow = (first.weekday() + 1) % 7
    shift = (dow - f_dow + 7) % 7
    return first + timedelta(days=shift + (nth - 1) * 7)


def last_dow_utc(year: int, month: int, dow: int) -> datetime:
    """UTC midnight of the last given weekday of a month."""
    last_day = datetime(
        year, month, calendar.monthrange(year, month)[1], tzinfo=timezone.utc
    )
    l_dow = (last_day.weekday() + 1) % 7
    back = (l_dow - dow + 7) % 7
    return last_day - timedelta(days=back)


def is_dst_at_utc(utc: datetime, rule: str, std_offset_hours: int) -> bool:
    """rule in {'NONE','EU','US'}."""
    if rule == "NONE":
        return False

    if rule == "EU":
        # Last Sunday of March 01:00 UTC -> last Sunday of October 01:00 UTC.
        start = last_dow_utc(utc.year, 3, 0) + timedelta(hours=1)
        end = last_dow_utc(utc.year, 10, 0) + timedelta(hours=1)
        return start <= utc < end

    # US: 2nd Sunday of March 02:00 local standard -> 1st Sunday of Nov 02:00 local daylight
    start_local_midnight = nth_dow_utc(utc.year, 3, 0, 2)
    end_local_midnight = nth_dow_utc(utc.year, 11, 0, 1)
    start_utc = start_local_midnight + timedelta(hours=2 - std_offset_hours)
    end_utc = end_local_midnight + timedelta(hours=2 - (std_offset_hours + 1))
    return start_utc <= utc < end_utc


def zone_window_utc(
    utc: datetime, std_offset_hours: int, rule: str, local_open_min: int, local_close_min: int
) -> tuple[int, int]:
    dst = is_dst_at_utc(utc, rule, std_offset_hours)
    off_min = std_offset_hours * 60 + (60 if dst else 0)
    return local_open_min - off_min, local_close_min - off_min


def in_minute_window(now_min: int, open_min: int, close_min: int) -> bool:
    n = now_min % 1440
    o = open_min % 1440
    c = close_min % 1440
    if o <= c:
        return o <= n < c
    return n >= o or n < c


# ---------------------------------------------------------------------------
# Ground truth via IANA tz database
# ---------------------------------------------------------------------------

LONDON = ZoneInfo("Europe/London")
NEWYORK = ZoneInfo("America/New_York")

LON_OPEN, LON_CLOSE = 8 * 60, 16 * 60 + 30  # 08:00 - 16:30 local
NY_OPEN, NY_CLOSE = 8 * 60, 17 * 60  # 08:00 - 17:00 local


def truth_window(day_utc: datetime, tz: ZoneInfo, open_min: int, close_min: int) -> tuple[int, int]:
    """Convert an exchange-local window on that local date into UTC minutes."""
    local_date = day_utc.astimezone(tz).date()
    o_local = datetime.combine(local_date, datetime.min.time(), tzinfo=tz) + timedelta(
        minutes=open_min
    )
    c_local = datetime.combine(local_date, datetime.min.time(), tzinfo=tz) + timedelta(
        minutes=close_min
    )
    o_utc = o_local.astimezone(timezone.utc)
    c_utc = c_local.astimezone(timezone.utc)
    return o_utc.hour * 60 + o_utc.minute, c_utc.hour * 60 + c_utc.minute


def truth_is_dst(utc: datetime, tz: ZoneInfo) -> bool:
    return utc.astimezone(tz).dst() != timedelta(0)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------


def test_dst_predicate(start_year: int, end_year: int) -> tuple[int, int, list[str]]:
    """Compare our DST predicate against tzdata, hourly, across years."""
    checked = failed = 0
    notes: list[str] = []
    t = datetime(start_year, 1, 1, tzinfo=timezone.utc)
    end = datetime(end_year, 12, 31, tzinfo=timezone.utc)
    while t <= end:
        for rule, tz, std in (("EU", LONDON, 0), ("US", NEWYORK, -5)):
            ours = is_dst_at_utc(t, rule, std)
            theirs = truth_is_dst(t, tz)
            checked += 1
            if ours != theirs:
                failed += 1
                if len(notes) < 12:
                    notes.append(f"  DST mismatch {rule} at {t:%Y-%m-%d %H:%M}Z: ours={ours} tz={theirs}")
        t += timedelta(hours=1)
    return checked, failed, notes


def test_session_windows(start_year: int, end_year: int) -> tuple[int, int, list[str]]:
    """Compare our per-date UTC session windows against tzdata."""
    checked = failed = 0
    notes: list[str] = []
    d = datetime(start_year, 1, 1, 12, 0, tzinfo=timezone.utc)  # midday anchor
    end = datetime(end_year, 12, 31, tzinfo=timezone.utc)
    while d <= end:
        if d.weekday() < 5:  # weekdays only
            for label, std, rule, tz, om, cm in (
                ("LON", 0, "EU", LONDON, LON_OPEN, LON_CLOSE),
                ("NY", -5, "US", NEWYORK, NY_OPEN, NY_CLOSE),
            ):
                ours = zone_window_utc(d, std, rule, om, cm)
                ours = (ours[0] % 1440, ours[1] % 1440)
                theirs = truth_window(d, tz, om, cm)
                checked += 1
                if ours != theirs:
                    failed += 1
                    if len(notes) < 12:
                        notes.append(
                            f"  {label} window mismatch {d:%Y-%m-%d}: "
                            f"ours={ours[0]//60:02d}:{ours[0]%60:02d}-{ours[1]//60:02d}:{ours[1]%60:02d} "
                            f"tz={theirs[0]//60:02d}:{theirs[0]%60:02d}-{theirs[1]//60:02d}:{theirs[1]%60:02d}"
                        )
        d += timedelta(days=1)
    return checked, failed, notes


def show_overlap_table() -> None:
    """
    Print the London/NY overlap in UTC for dates that straddle both DST
    transitions. This is the table you should sanity-check by eye.
    """
    interesting = [
        ("mid-winter", datetime(2024, 1, 17, 12, tzinfo=timezone.utc)),
        ("after US switch, before EU", datetime(2024, 3, 13, 12, tzinfo=timezone.utc)),
        ("after both switch", datetime(2024, 4, 3, 12, tzinfo=timezone.utc)),
        ("mid-summer", datetime(2024, 7, 17, 12, tzinfo=timezone.utc)),
        ("after EU switch, before US", datetime(2024, 10, 30, 12, tzinfo=timezone.utc)),
        ("after both back", datetime(2024, 11, 13, 12, tzinfo=timezone.utc)),
        ("2025 spring gap", datetime(2025, 3, 12, 12, tzinfo=timezone.utc)),
        ("2025 autumn gap", datetime(2025, 10, 29, 12, tzinfo=timezone.utc)),
    ]
    print("\nLondon/NY overlap window in UTC (computed by the EA's own arithmetic)")
    print("-" * 78)
    print(f"{'scenario':<30} {'date':<12} {'London':<14} {'New York':<14} {'OVERLAP':<14}")
    print("-" * 78)
    for label, d in interesting:
        lo, lc = zone_window_utc(d, 0, "EU", LON_OPEN, LON_CLOSE)
        no, nc = zone_window_utc(d, -5, "US", NY_OPEN, NY_CLOSE)
        oo, oc = max(lo, no), min(lc, nc)
        fmt = lambda a, b: f"{a//60:02d}:{a%60:02d}-{b//60:02d}:{b%60:02d}"
        dur = oc - oo
        print(
            f"{label:<30} {d:%Y-%m-%d}   {fmt(lo,lc):<14} {fmt(no,nc):<14} "
            f"{fmt(oo,oc):<14} ({dur} min)"
        )
    print("-" * 78)
    print("Note how the overlap SHIFTS by one hour during the two transition gaps.")
    print("An EA using fixed server-time constants trades the wrong hours on those days.")


def test_minute_window_wrap() -> tuple[int, int, list[str]]:
    """The wrap-around membership test must handle windows crossing midnight."""
    cases = [
        # (now, open, close, expected)
        (13 * 60, 12 * 60, 16 * 60, True),
        (11 * 60, 12 * 60, 16 * 60, False),
        (16 * 60, 12 * 60, 16 * 60, False),  # close is exclusive
        (12 * 60, 12 * 60, 16 * 60, True),  # open is inclusive
        (23 * 60, 22 * 60, 2 * 60, True),  # wraps midnight
        (1 * 60, 22 * 60, 2 * 60, True),  # wraps midnight, after 00:00
        (5 * 60, 22 * 60, 2 * 60, False),
        (0, 22 * 60, 2 * 60, True),
        (13 * 60, -60, 16 * 60, True),  # negative open normalises to 23:00
    ]
    checked = failed = 0
    notes: list[str] = []
    for now, o, c, expected in cases:
        got = in_minute_window(now, o, c)
        checked += 1
        if got != expected:
            failed += 1
            notes.append(f"  wrap case now={now} open={o} close={c}: got {got}, want {expected}")
    return checked, failed, notes


def main() -> int:
    print("=" * 78)
    print("Apex Clock.mqh arithmetic verification against the IANA tz database")
    print("=" * 78)

    total_failed = 0

    c, f, notes = test_dst_predicate(2015, 2030)
    print(f"\n[1] DST predicate, hourly 2015-2030 : {c:,} checks, {f} failures")
    total_failed += f
    for n in notes:
        print(n)

    c, f, notes = test_session_windows(2015, 2030)
    print(f"[2] Session windows, daily 2015-2030: {c:,} checks, {f} failures")
    total_failed += f
    for n in notes:
        print(n)

    c, f, notes = test_minute_window_wrap()
    print(f"[3] Minute-window wrap-around logic : {c} checks, {f} failures")
    total_failed += f
    for n in notes:
        print(n)

    show_overlap_table()

    print()
    if total_failed == 0:
        print("RESULT: PASS - the EA's DST and session arithmetic matches tzdata exactly.")
        return 0
    print(f"RESULT: FAIL - {total_failed} mismatches. Fix Clock.mqh before trading.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
