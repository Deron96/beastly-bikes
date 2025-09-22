from datetime import date, datetime, timedelta
import os
import random
import psycopg2
from dotenv import load_dotenv

MACHINES = ("frame", "seat", "wheel")
MACHINE_MAP = {"frame": "FRAME-01", "seat": "SEAT-01", "wheel": "WHEEL-01"}
WEEK_START_ISO_DOW = 0   # 0=Mon ... 6=Sun
STEP_MIN = 60            # treat each run as this many minutes (60 = 1 hour)

def connect():
    load_dotenv()
    return psycopg2.connect(
        host=os.getenv("PGHOST2"), port=os.getenv("PGPORT2"), dbname=os.getenv("PGDATABASE2"),
        user=os.getenv("PGUSER2"), password=os.getenv("PGPASSWORD2"),
    )

def week_bounds():
    today = date.today()
    offset = (today.weekday() - WEEK_START_ISO_DOW) % 7
    week_of = today - timedelta(days=offset)
    start = datetime.combine(week_of, datetime.min.time())
    end = start + timedelta(days=7)
    return week_of, start, end

def fetch_products(cur):
    cur.execute(
        """
        SELECT product_id,
               COALESCE(avg_gross_profit, sales_price - avg_total_cost) AS profit,
               frame, seat, wheels
        FROM products
        """
    )
    return [
        {
            "product_id": r[0],
            "profit": float(r[1]) if r[1] is not None else 0.0,
            "frame": r[2], "seat": r[3], "wheels": r[4],
        }
        for r in cur.fetchall()
    ]

def fetch_part_rates(cur):
    """
    Pull fixed production rates (units/hour) per PART.
    If you actually stored rates on a different table/column, adjust this SELECT.
    """
    cur.execute("SELECT part_id, avg_qty_per_hr FROM parts")
    return {pid: float(rate) if rate is not None else 0.0 for (pid, rate) in cur.fetchall()}

def fetch_schedule(cur, week_of):
    cur.execute(
        """SELECT product_id, SUM(quantity)::bigint FROM production_schedule
           WHERE week_of=%s GROUP BY product_id""",
        (week_of,),
    )
    return {pid: int(q) for (pid, q) in cur.fetchall()}

def fetch_prob_up(cur):
    cur.execute(
        """SELECT machine_id, prob_running_next_hr FROM machines
           WHERE machine_id = ANY(%s)""",
        ([MACHINE_MAP[m] for m in MACHINES],),
    )
    return {mid: float(p) if p is not None else 1.0 for (mid, p) in cur.fetchall()}

def produced_this_week(cur, machine_id, start, end):
    cur.execute(
        """SELECT part_id, COALESCE(SUM(quantity),0)::bigint
             FROM hourly_production
            WHERE datetime >= %s AND datetime < %s
              AND machine_id=%s AND quantity IS NOT NULL
            GROUP BY part_id""",
        (start, end, machine_id),
    )
    return {pid: int(q) for (pid, q) in cur.fetchall()}

def build_plan(products, schedule):
    """Return (totals, queue) per machine.
       totals[m][part_id] = total units needed this week.
       queue[m] = ordered PART IDs by first appearance in profit-sorted products.
    """
    ranked = sorted(
        [p for p in products if p["product_id"] in schedule],
        key=lambda p: p["profit"], reverse=True,
    )
    totals = {"frame": {}, "seat": {}, "wheel": {}}
    queue  = {"frame": [],  "seat": [],  "wheel": []}
    seen   = {"frame": set(), "seat": set(), "wheel": set()}

    for p in ranked:
        qty = schedule[p["product_id"]]
        # frame and seat: 1 per bike
        if p["frame"]:
            totals["frame"][p["frame"]] = totals["frame"].get(p["frame"], 0) + qty
            if p["frame"] not in seen["frame"]:
                queue["frame"].append(p["frame"]); seen["frame"].add(p["frame"])
        if p["seat"]:
            totals["seat"][p["seat"]] = totals["seat"].get(p["seat"], 0) + qty
            if p["seat"] not in seen["seat"]:
                queue["seat"].append(p["seat"]); seen["seat"].add(p["seat"])
        # wheels: 2 per bike, unless wheel-only product → 1 per unit
        if p["wheels"]:
            mult = 1 if (p["frame"] is None and p["seat"] is None) else 2
            totals["wheel"][p["wheels"]] = totals["wheel"].get(p["wheels"], 0) + qty * mult
            if p["wheels"] not in seen["wheel"]:
                queue["wheel"].append(p["wheels"]); seen["wheel"].add(p["wheels"])

    return totals, queue

def insert_row(cur, ts, machine_id, part_id, qty, status):
    cur.execute(
        """INSERT INTO hourly_production
               (datetime, machine_id, part_id, quantity, machine_status,
                percent_of_product_complete, percent_of_weekly_schedule)
         VALUES (%s,%s,%s,%s,%s,NULL,NULL)""",
        (ts, machine_id, part_id, qty, status),
    )

def run_once():
    ts = datetime.now()
    week_of, start, end = week_bounds()
    with connect() as conn, conn.cursor() as cur:
        products   = fetch_products(cur)
        schedule   = fetch_schedule(cur, week_of)
        part_rate  = fetch_part_rates(cur)           # NEW: part_id -> units/hour
        prob       = fetch_prob_up(cur)
        totals, queue = build_plan(products, schedule)

        for m in MACHINES:
            machine_id = MACHINE_MAP[m]

            # If nothing planned for this machine → log COMPLETE & continue
            if not queue[m]:
                insert_row(cur, ts, machine_id, None, 0, "COMPLETE")
                continue

            # Already produced this week per part
            already = produced_this_week(cur, machine_id, start, end)

            # First PART in queue with remaining > 0
            target = None
            for part_id in queue[m]:
                remaining = totals[m].get(part_id, 0) - already.get(part_id, 0)
                if remaining > 0:
                    target = (part_id, remaining)
                    break

            if target is None:
                insert_row(cur, ts, machine_id, None, 0, "COMPLETE")
                continue

            # Simple UP/DOWN model (set machines.prob_running_next_hr = 1.0 to disable randomness)
            p_up = prob.get(machine_id, 1.0)
            if random.random() >= p_up:
                insert_row(cur, ts, machine_id, target[0], 0, "DOWN")
                continue

            # Produce EXACT fixed rate for this part, scaled by STEP_MIN
            rate = part_rate.get(target[0], 0.0)                   # units/hour
            capacity = max(0, int(round(rate * (STEP_MIN / 60.0))))  # units this run
            make = min(capacity, target[1])

            insert_row(cur, ts, machine_id, target[0], make, "UP")

        conn.commit()

    print(f"[{ts:%Y-%m-%d %H:%M}] Ultra-simple step wrote rows.")

if __name__ == "__main__":
    run_once()
