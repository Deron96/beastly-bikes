# Imports
from datetime import date, timedelta
import os, random, math
from dotenv import load_dotenv
import psycopg2

# Knobs
MIN_HRS = 112.0
MAX_HRS = 128.0
MIN_QTY = 20
MAX_QTY = 200

# Set start of week
START_IDX = 0  # 0=Mon, 6=Sun
today = date.today()
days_since_start = (today.weekday() - START_IDX) % 7
week_of = today - timedelta(days=days_since_start)

# Connect to Postgres
load_dotenv()
conn = psycopg2.connect(
    host=os.getenv("PGHOST2"),
    port=os.getenv("PGPORT2"),
    dbname=os.getenv("PGDATABASE2"),
    user=os.getenv("PGUSER2"),
    password=os.getenv("PGPASSWORD2"),
)

# --- fetch bikes, seat-only, wheel-only with per-unit hours ---
BIKES_HRS = """
SELECT
  p.product_id,
  1.0 / pf.avg_qty_per_hr AS frame_hr,   -- 1 frame
  1.0 / ps.avg_qty_per_hr AS seat_hr,    -- 1 seat
  2.0 / pw.avg_qty_per_hr AS wheel_hr    -- 2 wheels
FROM products p
JOIN parts pf ON pf.part_id = p.frame
JOIN parts ps ON ps.part_id = p.seat
JOIN parts pw ON pw.part_id = p.wheels
WHERE p.frame IS NOT NULL
  AND p.seat IS NOT NULL
  AND p.wheels IS NOT NULL
  AND pf.avg_qty_per_hr > 0
  AND ps.avg_qty_per_hr > 0
  AND pw.avg_qty_per_hr > 0;
"""

SEATS_ONLY_HRS = """
SELECT
  p.product_id,
  0.0 AS frame_hr,
  1.0 / ps.avg_qty_per_hr AS seat_hr,
  0.0 AS wheel_hr
FROM products p
JOIN parts ps ON ps.part_id = p.seat
WHERE p.frame IS NULL
  AND p.seat IS NOT NULL
  AND p.wheels IS NULL
  AND ps.avg_qty_per_hr > 0;
"""

WHEELS_ONLY_HRS = """
SELECT
  p.product_id,
  0.0 AS frame_hr,
  0.0 AS seat_hr,
  1.0 / pw.avg_qty_per_hr AS wheel_hr
FROM products p
JOIN parts pw ON pw.part_id = p.wheels
WHERE p.frame IS NULL
  AND p.seat IS NULL
  AND p.wheels IS NOT NULL
  AND pw.avg_qty_per_hr > 0;
"""

with conn, conn.cursor() as cur:
    cur.execute(BIKES_HRS);      bikes      = cur.fetchall()
    cur.execute(SEATS_ONLY_HRS); seat_only  = cur.fetchall()
    cur.execute(WHEELS_ONLY_HRS);wheel_only = cur.fetchall()

# Cast any Decimals to floats
bikes      = [(pid, float(fh), float(sh), float(wh)) for pid, fh, sh, wh in bikes]
seat_only  = [(pid, float(fh), float(sh), float(wh)) for pid, fh, sh, wh in seat_only]
wheel_only = [(pid, float(fh), float(sh), float(wh)) for pid, fh, sh, wh in wheel_only]

# --- build plan ---
hours = {"frame": 0.0, "seat": 0.0, "wheel": 0.0}
plan  = {}

def cap_units(pid_fh_sh_wh):
    _, fh, sh, wh = pid_fh_sh_wh
    caps = []
    for m, per in (("frame", fh), ("seat", sh), ("wheel", wh)):
        remaining = MAX_HRS - hours[m]
        cap = int(remaining // per) if per > 0 and remaining > 0 else 0
        caps.append(max(0, cap))
    return min(caps)

# 1) Fill bikes until frame is inside [MIN_HRS, MAX_HRS] or no capacity
attempts = 0
MAX_ATTEMPTS = 5000
while hours["frame"] < MIN_HRS and attempts < MAX_ATTEMPTS:
    attempts += 1
    if not bikes:
        break
    pid, fh, sh, wh = random.choice(bikes)
    hard_cap = cap_units((pid, fh, sh, wh))
    if hard_cap < MIN_QTY:
        continue
    qty = min(random.randint(MIN_QTY, MAX_QTY), hard_cap)
    plan[pid] = plan.get(pid, 0) + qty
    hours["frame"] += fh * qty
    hours["seat"]  += sh * qty
    hours["wheel"] += wh * qty
    if hours["frame"] > MAX_HRS:
        # Shouldn't happen due to cap, but guard anyway
        break

# 2) Seat top-up across up to 3 SKUs (last one may exceed MAX_QTY to finish)
if hours["seat"] < MIN_HRS and seat_only:
    seats_pick = sorted(seat_only, key=lambda t: t[2])[:3]  # fastest first by seat_hr
    for i, (pid, _, seat_hr, _) in enumerate(seats_pick):
        if hours["seat"] >= MIN_HRS or seat_hr <= 0:
            break
        room = MAX_HRS - hours["seat"]
        if room <= 0:
            break
        units_max = int(room // seat_hr)
        if units_max <= 0:
            break
        deficit = max(0.0, MIN_HRS - hours["seat"])
        units_need = math.ceil(deficit / seat_hr) if deficit > 0 else 0
        if i < len(seats_pick) - 1:
            if units_max < MIN_QTY:
                continue
            qty = min(MAX_QTY, units_max, max(MIN_QTY, units_need))
        else:
            qty = min(units_max, max(MIN_QTY, units_need))  # last SKU can exceed MAX_QTY
        if qty <= 0:
            continue
        if qty == units_need and qty < units_max:
            qty += 1  # nudge inside the band
        plan[pid] = plan.get(pid, 0) + qty
        hours["seat"] += seat_hr * qty

# 3) Wheel top-up across up to 5 SKUs (last one may exceed MAX_QTY to finish)
if hours["wheel"] < MIN_HRS and wheel_only:
    wheels_pick = sorted(wheel_only, key=lambda t: t[3])[:5]  # fastest first by wheel_hr
    for i, (pid, _, _, wheel_hr) in enumerate(wheels_pick):
        if hours["wheel"] >= MIN_HRS or wheel_hr <= 0:
            break
        room = MAX_HRS - hours["wheel"]
        if room <= 0:
            break
        units_max = int(room // wheel_hr)
        if units_max <= 0:
            break
        deficit = max(0.0, MIN_HRS - hours["wheel"])
        units_need = math.ceil(deficit / wheel_hr) if deficit > 0 else 0
        if i < len(wheels_pick) - 1:
            if units_max < MIN_QTY:
                continue
            qty = min(MAX_QTY, units_max, max(MIN_QTY, units_need))
        else:
            qty = min(units_max, max(MIN_QTY, units_need))  # last SKU can exceed MAX_QTY
        if qty <= 0:
            continue
        if qty == units_need and qty < units_max:
            qty += 1
        plan[pid] = plan.get(pid, 0) + qty
        hours["wheel"] += wheel_hr * qty

# 4) UPSERT
UPSERT = """
INSERT INTO production_schedule (week_of, product_id, quantity)
VALUES (%s, %s, %s)
ON CONFLICT (week_of, product_id)
DO UPDATE SET quantity = EXCLUDED.quantity;
"""
with conn, conn.cursor() as cur:
    for pid, qty in plan.items():
        cur.execute(UPSERT, (week_of, pid, qty))

print(f"Week {week_of} → items: {len(plan)}")
print(f"Hours: frame={hours['frame']:.2f}, seat={hours['seat']:.2f}, wheel={hours['wheel']:.2f}")
for pid, qty in sorted(plan.items()):
    print(f"  {pid}: {qty}")
