#!/usr/bin/env python3
"""
Generate a deliberately MESSY compliance-program dataset for a dbt practice lab.

Outputs
  data/raw/*.csv                        -> files you upload to Snowflake (the "bronze"/RAW layer)
  dbt_project/seeds/value_mapping.csv   -> lookup table dbt uses to standardise messy values

The mess is intentional, so there is something real for dbt to clean:
  * mixed date formats (YYYY-MM-DD, MM/DD/YYYY, DD-Mon-YYYY)
  * inconsistent casing / whitespace / spellings ("Finance", "FIN", "finance ")
  * exact duplicate rows and "newer version of the same row" duplicates
  * orphan foreign keys (tests pointing to a control that does not exist)
  * logically impossible values (issue closed BEFORE it was opened)
  * NULLs where a value is expected

Run:  python scripts/generate_data.py            (from the lab root folder)
Seeded, so you always get the same data.
"""
import argparse
import csv
import math
import random
from datetime import date, timedelta
from pathlib import Path

AS_OF = date(2026, 11, 1)          # "today" for the dataset; matches dbt var as_of_date
LAST_TEST_MONTH = (2026, 10)

# --------------------------------------------------------------------------------------
# Canonical value -> list of messy spellings that appear in the raw data.
# The same dictionaries are written out as the dbt seed `value_mapping.csv`.
# --------------------------------------------------------------------------------------
DEPARTMENT = {
    "Finance": ["Finance", "finance", "FINANCE ", "Fin", "Finance Dept"],
    "IT": ["IT", "it", "Information Technology", "I.T."],
    "HR": ["HR", "hr", "Human Resources", "human resources "],
    "Legal": ["Legal", "LEGAL", "legal "],
    "Operations": ["Operations", "operations", "Ops", "OPS"],
    "Procurement": ["Procurement", "procurement", "Purchasing"],
    "Security": ["Security", "security", "InfoSec", "Information Security"],
    "Customer Support": ["Customer Support", "customer support", "Support", "Cust Support"],
}
REGION = {
    "North America": ["North America", "north america", "NA", "N. America"],
    "EMEA": ["EMEA", "emea", "Europe"],
    "APAC": ["APAC", "apac", "Asia Pacific"],
    "LATAM": ["LATAM", "latam", "Latin America"],
}
TEST_RESULT = {
    "PASS": ["Pass", "PASS", "pass", "Passed", "P"],
    "FAIL": ["Fail", "FAIL", "failed", "F"],
    "PASS_WITH_EXCEPTIONS": ["Partial", "Pass w/ exceptions", "Pass with exceptions"],
    "NOT_TESTED": ["N/A", "Not Tested", "not tested"],
}
ISSUE_STATUS = {
    "OPEN": ["Open", "OPEN", "open", "New"],
    "IN_PROGRESS": ["In Progress", "in progress", "In-Progress", "WIP"],
    "CLOSED": ["Closed", "closed", "CLOSED", "Resolved", "Done"],
}
OVERDUE_RAW = "Overdue"      # a source system that stores a DERIVED state as if it were a status
LEVEL = {                    # used for control risk_level AND issue severity
    "LOW": ["Low", "LOW", "low", "L"],
    "MEDIUM": ["Medium", "MEDIUM", "Med", "M"],
    "HIGH": ["High", "HIGH", "high", "H"],
    "CRITICAL": ["Critical", "CRITICAL", "Crit"],
}
FRAMEWORK = {
    "SOX": ["SOX", "sox", "Sox"],
    "ISO 27001": ["ISO 27001", "ISO27001", "iso 27001"],
    "SOC 2": ["SOC 2", "SOC2", "soc 2"],
    "GDPR": ["GDPR", "gdpr"],
    "PCI DSS": ["PCI DSS", "PCI-DSS", "pci dss"],
}
FREQUENCY = {
    "MONTHLY": ["Monthly", "monthly", "MONTHLY"],
    "QUARTERLY": ["Quarterly", "quarterly", "Qtrly"],
    "ANNUALLY": ["Annually", "Annual", "yearly", "ANNUAL"],
}
BOOL_TRUE = ["Y", "yes", "TRUE", "1", "Yes"]
BOOL_FALSE = ["N", "no", "FALSE", "0"]

MAPPING_DOMAINS = {
    "department": DEPARTMENT, "region": REGION, "test_result": TEST_RESULT,
    "issue_status": ISSUE_STATUS, "level": LEVEL, "framework": FRAMEWORK,
    "frequency": FREQUENCY,
}

# (framework, control name, owner department, risk level, test frequency)
CONTROLS = [
    ("SOX", "Journal entry approval", "Finance", "HIGH", "MONTHLY"),
    ("SOX", "Bank reconciliation review", "Finance", "HIGH", "MONTHLY"),
    ("SOX", "Segregation of duties review", "Finance", "CRITICAL", "QUARTERLY"),
    ("SOX", "Financial close checklist sign-off", "Finance", "MEDIUM", "MONTHLY"),
    ("SOX", "Revenue recognition review", "Finance", "CRITICAL", "QUARTERLY"),
    ("SOX", "Vendor master change approval", "Procurement", "HIGH", "MONTHLY"),
    ("SOX", "Accounts payable three-way match", "Procurement", "MEDIUM", "MONTHLY"),
    ("SOX", "Fixed asset reconciliation", "Finance", "LOW", "ANNUALLY"),
    ("ISO 27001", "Privileged access review", "Security", "CRITICAL", "QUARTERLY"),
    ("ISO 27001", "Backup restoration test", "IT", "HIGH", "QUARTERLY"),
    ("ISO 27001", "Vulnerability remediation tracking", "Security", "HIGH", "MONTHLY"),
    ("ISO 27001", "IT asset inventory reconciliation", "IT", "MEDIUM", "QUARTERLY"),
    ("ISO 27001", "Security policy acknowledgment", "HR", "LOW", "ANNUALLY"),
    ("ISO 27001", "Physical access log review", "Operations", "MEDIUM", "MONTHLY"),
    ("ISO 27001", "Change management approval", "IT", "HIGH", "MONTHLY"),
    ("ISO 27001", "Incident response drill", "Security", "MEDIUM", "ANNUALLY"),
    ("SOC 2", "New hire background checks", "HR", "MEDIUM", "QUARTERLY"),
    ("SOC 2", "Terminated user access revocation", "IT", "CRITICAL", "MONTHLY"),
    ("SOC 2", "Encryption at rest verification", "Security", "HIGH", "QUARTERLY"),
    ("SOC 2", "Security alert triage review", "Security", "HIGH", "MONTHLY"),
    ("SOC 2", "Vendor risk assessment", "Procurement", "MEDIUM", "ANNUALLY"),
    ("SOC 2", "Business continuity plan test", "Operations", "MEDIUM", "ANNUALLY"),
    ("SOC 2", "Production change peer review", "IT", "HIGH", "MONTHLY"),
    ("SOC 2", "Customer data access audit", "Customer Support", "HIGH", "QUARTERLY"),
    ("GDPR", "Data subject request SLA check", "Legal", "HIGH", "MONTHLY"),
    ("GDPR", "Records of processing update", "Legal", "MEDIUM", "QUARTERLY"),
    ("GDPR", "Data retention purge verification", "IT", "MEDIUM", "QUARTERLY"),
    ("GDPR", "Cookie consent audit", "Legal", "LOW", "ANNUALLY"),
    ("GDPR", "Third-party DPA review", "Procurement", "MEDIUM", "ANNUALLY"),
    ("GDPR", "Privacy impact assessment", "Legal", "HIGH", "QUARTERLY"),
    ("GDPR", "Breach notification drill", "Security", "CRITICAL", "ANNUALLY"),
    ("GDPR", "Cross-border transfer review", "Legal", "MEDIUM", "QUARTERLY"),
    ("PCI DSS", "Cardholder data discovery scan", "Security", "CRITICAL", "QUARTERLY"),
    ("PCI DSS", "Firewall rule review", "IT", "HIGH", "QUARTERLY"),
    ("PCI DSS", "Approved scanning vendor scan", "Security", "HIGH", "QUARTERLY"),
    ("PCI DSS", "Encryption key rotation check", "Security", "CRITICAL", "ANNUALLY"),
    ("PCI DSS", "Payment terminal inspection", "Operations", "MEDIUM", "MONTHLY"),
    ("PCI DSS", "Cardholder environment access review", "IT", "HIGH", "MONTHLY"),
    ("PCI DSS", "Audit log retention check", "IT", "MEDIUM", "MONTHLY"),
    ("PCI DSS", "Penetration test remediation", "Security", "HIGH", "ANNUALLY"),
]
INACTIVE_CONTROL_IDX = {7, 21, 34}   # retired mid-2025

COURSES = ["Ethics Fundamentals", "Anti-Bribery Training", "Data Privacy Essentials", "Security Awareness"]
FIRST = ["Aisha", "Ben", "Carlos", "Diana", "Ethan", "Fatima", "George", "Hannah", "Ivan", "Julia",
         "Kevin", "Lena", "Marcus", "Nina", "Omar", "Priya", "Quinn", "Rosa", "Sam", "Tara",
         "Umar", "Vera", "Will", "Xia", "Yusuf", "Zoe", "Arjun", "Bella", "Chen", "Dmitri"]
LAST = ["Anderson", "Brooks", "Chen", "Diaz", "Evans", "Foster", "Garcia", "Hughes", "Iyer", "Jones",
        "Khan", "Lopez", "Miller", "Nguyen", "Okafor", "Patel", "Quinn", "Rossi", "Singh", "Tanaka",
        "Usman", "Vargas", "Walker", "Xu", "Young", "Zhang", "Schmidt", "Murphy", "Costa", "Novak"]
LOCATIONS = ["Dallas, TX", "Denver, CO", "Boston, MA", "London, UK", "Singapore", "Sao Paulo, BR", "Toronto, CA"]
DEPT_HEADCOUNT = {"Finance": 18, "IT": 30, "HR": 8, "Legal": 8, "Operations": 30,
                  "Procurement": 12, "Security": 18, "Customer Support": 26}
NOTES = [None, None, None, None, "Evidence reviewed by internal audit", "Re-performed by tester",
         "  Sample selected from system report  ", "Awaiting manager sign-off",
         "Exception noted,  see ticket", "Control owner out of office; delayed"]
SLA_DAYS = {"CRITICAL": 30, "HIGH": 60, "MEDIUM": 90, "LOW": 120}
LEVELS = ["LOW", "MEDIUM", "HIGH", "CRITICAL"]


def main():
    ap = argparse.ArgumentParser()
    root = Path(__file__).resolve().parent.parent
    ap.add_argument("--raw-dir", default=str(root / "data" / "raw"))
    ap.add_argument("--seed-dir", default=str(root / "dbt_project" / "seeds"))
    args = ap.parse_args()
    raw_dir, seed_dir = Path(args.raw_dir), Path(args.seed_dir)
    raw_dir.mkdir(parents=True, exist_ok=True)
    seed_dir.mkdir(parents=True, exist_ok=True)

    rng = random.Random(42)

    def mdate(d):
        """Render a date in one of three formats (the classic multi-source mess)."""
        if d is None:
            return ""
        r = rng.random()
        if r < 0.62:
            return d.isoformat()
        if r < 0.88:
            return d.strftime("%m/%d/%Y")
        return d.strftime("%d-%b-%Y")

    def v(domain, std):
        return rng.choice(domain[std])

    def pad(s):
        """Occasionally add stray whitespace / double spaces."""
        r = rng.random()
        if r < 0.04:
            return " " + s
        if r < 0.08:
            return s + "  "
        return s

    # ---------------------------------------------------------------- employees
    employees, emp_rows = [], []
    n = 1001
    for dept, count in DEPT_HEADCOUNT.items():
        head = None
        for i in range(count):
            eid = f"E{n}"
            n += 1
            fn, ln = rng.choice(FIRST), rng.choice(LAST)
            status = "Active"
            r = rng.random()
            if r > 0.97:
                status = "On Leave"
            elif r > 0.88:
                status = "Terminated"
            hire = date(2014, 1, 1) + timedelta(days=rng.randint(0, 4000 if i else 800))
            emp = dict(id=eid, first=fn, last=ln, dept=dept, status=status, hire=hire,
                       loc=rng.choice(LOCATIONS), mgr=None if i == 0 else head)
            if i == 0:
                head = eid
                emp["status"] = "Active"
            employees.append(emp)
    emp_by_id = {e["id"]: e for e in employees}
    active_by_dept = {d: [e for e in employees if e["dept"] == d and e["status"] == "Active"] for d in DEPT_HEADCOUNT}

    def name_raw(e):
        nm = f"{e['first']} {e['last']}"
        return rng.choice([nm, nm.upper(), nm.lower(), f"  {e['first']}   {e['last']} ", nm])

    def emp_row(e, updated):
        email = "" if rng.random() < 0.03 else f"{e['first']}.{e['last']}.{e['id'][1:]}@acmecorp.example".lower()
        if email and rng.random() < 0.1:
            email = email.upper()
        status_raw = {"Active": rng.choice(["Active", "ACTIVE", "active ", "Active"]),
                      "Terminated": rng.choice(["Terminated", "terminated", "TERMINATED"]),
                      "On Leave": rng.choice(["On Leave", "on leave"])}[e["status"]]
        return [e["id"], name_raw(e), email, v(DEPARTMENT, e["dept"]), e["loc"],
                mdate(e["hire"]), status_raw, e["mgr"] or "", updated.strftime("%Y-%m-%d %H:%M:%S")]

    from datetime import datetime
    for e in employees:
        upd = datetime(2025, 1, 1) + timedelta(days=rng.randint(0, 300), seconds=rng.randint(0, 86000))
        emp_rows.append(emp_row(e, upd))
    # "newer version of the same employee" duplicates: dept move / termination / relocation
    movers = rng.sample([e for e in employees if e["mgr"]], 9)
    for k, e in enumerate(movers):
        newer = dict(e)
        if k % 3 == 0:
            newer["dept"] = rng.choice([d for d in DEPT_HEADCOUNT if d != e["dept"]])
        elif k % 3 == 1:
            newer["status"] = "Terminated"
        else:
            newer["loc"] = rng.choice([l for l in LOCATIONS if l != e["loc"]])
        upd = datetime(2026, 7, 1) + timedelta(days=rng.randint(0, 90))
        emp_rows.append(emp_row(newer, upd))
        emp_by_id[e["id"]] = newer           # truth = latest version
    for e in employees:                      # keep truth consistent for downstream generation
        e.update(emp_by_id[e["id"]])
    active_by_dept = {d: [e for e in employees if e["dept"] == d and e["status"] == "Active"] for d in DEPT_HEADCOUNT}
    emp_rows += rng.sample(emp_rows[:150], 3)            # exact duplicates
    rng.shuffle(emp_rows)

    # ---------------------------------------------------------------- controls
    controls, ctl_rows = [], []
    for i, (fw, name, dept, risk, freq) in enumerate(CONTROLS, start=1):
        cid = f"CTL-{i:03d}"
        active = (i - 1) not in INACTIVE_CONTROL_IDX
        controls.append(dict(id=cid, fw=fw, name=name, dept=dept, risk=risk, freq=freq, active=active))
        ctl_rows.append([cid, pad(name) if rng.random() < 0.1 else name, v(FRAMEWORK, fw), v(DEPARTMENT, dept),
                         v(LEVEL, risk), v(FREQUENCY, freq),
                         rng.choice(BOOL_TRUE if active else BOOL_FALSE)])
    ctl_by_id = {c["id"]: c for c in controls}

    # ---------------------------------------------------------------- control tests
    def schedule(freq):
        if freq == "MONTHLY":
            return [(y, m) for y in (2025, 2026) for m in range(1, 13) if (y, m) <= LAST_TEST_MONTH]
        if freq == "QUARTERLY":
            return [(2025, 3), (2025, 6), (2025, 9), (2025, 12), (2026, 3), (2026, 6), (2026, 9)]
        m = rng.randint(1, 10)
        return [(2025, m), (2026, m)]

    base_pass = {"LOW": 0.92, "MEDIUM": 0.86, "HIGH": 0.80, "CRITICAL": 0.74}
    fw_mod = {"PCI DSS": -0.04, "GDPR": -0.03, "SOX": 0.02}
    sample_by_freq = {"MONTHLY": 25, "QUARTERLY": 40, "ANNUALLY": 60}
    tests = []
    tid = 1
    for c in controls:
        regions = rng.sample(list(REGION), 3)
        sched = schedule(c["freq"])
        if not c["active"]:
            sched = [s for s in sched if s <= (2025, 6)]
        for (y, m) in sched:
            for reg in regions:
                if rng.random() < 0.03:
                    continue
                d = date(y, m, rng.randint(18, 28))
                idx = (y - 2025) * 12 + m - 1
                p_pass = base_pass[c["risk"]] + 0.08 * idx / 21 + fw_mod.get(c["fw"], 0) + rng.uniform(-0.03, 0.03)
                p_pass = min(0.985, max(0.5, p_pass))
                if rng.random() < 0.03:
                    res = "NOT_TESTED"
                elif rng.random() < 0.015:
                    res = None
                elif rng.random() < p_pass:
                    res = "PASS"
                else:
                    res = "FAIL" if rng.random() < 0.62 else "PASS_WITH_EXCEPTIONS"
                ss = sample_by_freq[c["freq"]] + rng.randint(-5, 10)
                if res in ("NOT_TESTED", None):
                    ss, exc = None, None
                elif res == "PASS":
                    exc = 0
                elif res == "FAIL":
                    exc = rng.randint(2, max(3, int(ss * 0.3)))
                else:
                    exc = rng.randint(1, 3)
                tester = rng.choice([e for e in employees if e["dept"] in ("IT", "Security", "Finance", "Legal", "Procurement", "Operations")])
                tests.append(dict(id=f"T{tid:06d}", cid=c["id"], region=reg, tester=tester["id"], date=d,
                                  res=res, ss=ss, exc=exc, note=rng.choice(NOTES)))
                tid += 1

    def test_row(t, cid=None):
        res_raw = "" if t["res"] is None else v(TEST_RESULT, t["res"])
        cid_raw = cid or t["cid"]
        r = rng.random()
        if r < 0.04:
            cid_raw = cid_raw.lower()
        elif r < 0.06:
            cid_raw = " " + cid_raw + " "
        tester = t["tester"]
        r = rng.random()
        tester_raw = "" if r < 0.02 else (tester.lower() if r < 0.05 else tester)
        ss = "" if t["ss"] is None else (str(t["ss"]) if rng.random() > 0.01 else "n/a")
        exc = "" if t["exc"] is None else str(t["exc"])
        return [t["id"], cid_raw, v(REGION, t["region"]), tester_raw, mdate(t["date"]), res_raw, ss, exc, t["note"] or ""]

    test_rows = [test_row(t) for t in tests]
    # orphans: tests pointing at controls that do not exist
    for k, t in enumerate(rng.sample(tests, 3)):
        o = dict(t)
        o["id"] = f"T{tid:06d}"
        tid += 1
        test_rows.append(test_row(o, cid=["CTL-999", "CTL-999", "CTL-998"][k]))
    test_rows += rng.sample(test_rows[:len(tests)], 25)       # exact duplicate rows
    rng.shuffle(test_rows)

    # ---------------------------------------------------------------- issues
    issues = []
    iid = 1
    for t in tests:
        if t["res"] == "FAIL" and rng.random() < 0.85:
            pass
        elif t["res"] == "PASS_WITH_EXCEPTIONS" and rng.random() < 0.40:
            pass
        else:
            continue
        c = ctl_by_id[t["cid"]]
        li = LEVELS.index(c["risk"])
        r = rng.random()
        li = max(0, li - 1) if r < 0.15 else min(3, li + 1) if r < 0.30 else li
        sev = LEVELS[li]
        opened = t["date"] + timedelta(days=rng.randint(1, 7))
        due = opened + timedelta(days=SLA_DAYS[sev])
        stuck = rng.random() < 0.10
        dur = int(rng.lognormvariate(math.log(SLA_DAYS[sev] * 0.8), 0.55))
        closed = opened + timedelta(days=dur)
        if stuck or closed > date(2026, 10, 31):
            closed = None
        owner_pool = active_by_dept.get(c["dept"]) or employees
        owner = None if rng.random() < 0.03 else rng.choice(owner_pool)["id"]
        issues.append(dict(id=f"ISS-{iid:04d}", test=t["id"], sev=sev, opened=opened, due=due, closed=closed, owner=owner))
        iid += 1

    issue_rows = []
    bad_close = set(rng.sample(range(len(issues)), 4))
    closed_no_date = set(rng.sample([i for i, x in enumerate(issues) if x["closed"]], 4))
    null_sev = set(rng.sample(range(len(issues)), 2))
    for i, x in enumerate(issues):
        closed, status_std = x["closed"], None
        if i in bad_close:
            closed = x["opened"] - timedelta(days=rng.randint(1, 10))   # impossible: closed before opened
            status_raw = v(ISSUE_STATUS, "CLOSED")
        elif closed:
            status_raw = v(ISSUE_STATUS, "CLOSED")
            if i in closed_no_date:
                closed = None                                            # status closed, but no date
        elif x["due"] < AS_OF and rng.random() < 0.5:
            status_raw = OVERDUE_RAW
        else:
            status_raw = v(ISSUE_STATUS, rng.choice(["OPEN", "IN_PROGRESS"]))
        issue_rows.append([x["id"], x["test"], "" if i in null_sev else v(LEVEL, x["sev"]),
                           mdate(x["opened"]), mdate(x["due"]), mdate(closed), status_raw, x["owner"] or ""])
    issue_rows += rng.sample(issue_rows[:], 3)
    rng.shuffle(issue_rows)

    # ---------------------------------------------------------------- training
    train_rows = []
    for e in employees:
        for year in (2025, 2026):
            assigned = date(year, 1, 15)
            if e["hire"] > assigned:
                continue
            due = assigned + timedelta(days=60)
            for course in COURSES:
                p_done = (0.93 if year == 2025 else 0.86) * (0.4 if e["status"] == "Terminated" else 1)
                completed, score = None, ""
                if rng.random() < p_done:
                    late = rng.random() < 0.15
                    completed = assigned + timedelta(days=rng.randint(62, 100) if late else rng.randint(1, 58))
                    s = min(100, max(55, int(rng.gauss(88, 9))))
                    score = f"{s}%" if rng.random() < 0.15 else str(s)
                cname = rng.choice([course, course.lower(), f" {course} ", course.upper()])
                train_rows.append([e["id"], cname, mdate(assigned), mdate(due), mdate(completed), score])
    train_rows += rng.sample(train_rows[:], 15)
    train_rows += [["E9999", "Security Awareness", "2026-01-15", "2026-03-16", "", ""]]  # orphan employee
    rng.shuffle(train_rows)

    # ---------------------------------------------------------------- write files
    def write(name, header, rows):
        with open(raw_dir / name, "w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(header)
            w.writerows(rows)
        print(f"  {name:<28} {len(rows):>6} rows")

    print("Raw files ->", raw_dir)
    write("controls.csv", ["control_id", "control_name", "framework", "owner_department", "risk_level", "test_frequency", "is_active"], ctl_rows)
    write("employees.csv", ["employee_id", "full_name", "email", "department", "location", "hire_date", "employment_status", "manager_id", "updated_at"], emp_rows)
    write("control_tests.csv", ["test_id", "control_id", "region", "tested_by", "test_date", "test_result", "sample_size", "exceptions_found", "notes"], test_rows)
    write("issues.csv", ["issue_id", "test_id", "severity", "opened_date", "due_date", "closed_date", "status", "owner_employee_id"], issue_rows)
    write("training_completions.csv", ["employee_id", "course_name", "assigned_date", "due_date", "completed_date", "score"], train_rows)

    # mapping seed (lower/trim of every messy spelling -> canonical value)
    seen, map_rows = {}, []
    for domain, d in MAPPING_DOMAINS.items():
        for std, variants in d.items():
            for raw in variants:
                key = (domain, raw.strip().lower())
                assert seen.get(key, std) == std, f"conflicting mapping for {key}"
                if key not in seen:
                    seen[key] = std
                    map_rows.append([domain, key[1], std])
    map_rows.append(["issue_status", OVERDUE_RAW.lower(), "OPEN"])
    with open(seed_dir / "value_mapping.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["domain", "raw_value", "standard_value"])
        w.writerows(map_rows)
    print(f"Seed -> {seed_dir / 'value_mapping.csv'}  ({len(map_rows)} mappings)")


if __name__ == "__main__":
    main()
