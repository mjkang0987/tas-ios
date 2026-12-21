#!/usr/bin/env python3
"""'헤어살롱 봄' 견본 게스트 DB 생성. 사용: make_seed.py base.json out.json YYYY-MM-DD(KST 오늘)"""
import json, random, sys, datetime as dt

base = json.load(open(sys.argv[1]))
today = dt.date.fromisoformat(sys.argv[3])
D = lambda n: (today + dt.timedelta(days=n)).isoformat()
rnd = random.Random(42)

services = [
    ("남성커트", 30, "커트", 18000), ("여성커트", 30, "커트", 20000),
    ("일반펌", 90, "펌", 50000), ("디자인펌", 120, "펌", 90000),
    ("뿌리염색", 60, "컬러", 40000), ("전체염색", 90, "컬러", 70000),
    ("클리닉 3단계", 60, "크리닉", 50000),
]
S = {n: (m, p) for n, m, _, p in services}
assignees = [(1, "민호", "#00A896"), (2, "지수", "#E5484D"), (3, "하린", "#D98200")]
sched = [{"enabled": True, "start": "10:00", "end": "20:00"}] * 6 + [{"enabled": False, "start": "10:00", "end": "18:00"}]

names = ["강예린", "김민지", "문가은", "박준호", "배서진", "서지호", "송다은", "신우진",
         "오세훈", "윤채원", "이서연", "임도윤", "정하늘", "조하람", "최유나", "한지민"]
cid = {n: i + 1 for i, n in enumerate(names)}
new6 = {"강예린", "서지호", "신우진", "조하람", "문가은", "임도윤"}  # 최근 30일 첫 방문

res, rid = [], 0
def add(day, start, svc, who, aid, **kw):
    global rid
    rid += 1
    h, m = map(int, start.split(":"))
    end = h * 60 + m + S[svc][0]
    r = {"id": rid, "date": D(day), "startTime": start, "endTime": f"{end//60:02d}:{end%60:02d}",
         "service": svc, "customerId": cid[who], "assigneeId": aid, "price": S[svc][1],
         "channel": rnd.choice(["전화예약", "네이버예약", "현장방문"])}
    if day < 0:
        r.update(status="completed", paymentCompleted=True, paymentMethod=rnd.choice(["카드", "카드", "현금", "네이버페이"]))
    r.update(kw)
    res.append(r)

# 오늘 13건 (iPad 스크린샷과 같은 구성)
add(0, "10:00", "여성커트", "김민지", 2, status="completed", paymentCompleted=True, paymentMethod="카드")
add(0, "10:00", "일반펌", "이서연", 1, channel="전화예약", memo="지난번보다 컬 약하게")
add(0, "11:00", "여성커트", "최유나", 3)
add(0, "11:30", "남성커트", "박준호", 2)
add(0, "12:30", "뿌리염색", "윤채원", 3)
add(0, "13:00", "디자인펌", "정하늘", 2)
add(0, "13:30", "전체염색", "한지민", 1)
add(0, "15:00", "클리닉 3단계", "오세훈", 1)
add(0, "16:00", "여성커트", "배서진", 3)
add(0, "17:00", "남성커트", "송다은", 2)
add(0, "17:30", "디자인펌", "임도윤", 3)
add(0, "18:00", "여성커트", "강예린", 1)
add(0, "18:30", "뿌리염색", "조하람", 2)

old = [n for n in names if n not in new6]
slots = ["10:00", "11:00", "11:30", "13:00", "14:00", "15:30", "17:00"]
for day in range(-90, 31):
    if day == 0 or (today + dt.timedelta(days=day)).weekday() == 6:  # 일요일 휴무
        continue
    k = rnd.randint(1, 3) if day > 0 else rnd.randint(2, 5)
    for s in rnd.sample(slots, k):
        pool = old + ([n for n in new6] if day >= -28 else [])
        add(day, s, rnd.choice(list(S)), rnd.choice(pool), rnd.randint(1, 3))
# 김민지 지난 기록 많게, 미래 예약 몇 건
for d, s, svc, a in [(-15, "13:00", "일반펌", 2), (-23, "11:30", "전체염색", 1), (-40, "10:00", "여성커트", 3),
                     (6, "10:00", "디자인펌", 1), (9, "10:00", "일반펌", 2), (13, "10:00", "디자인펌", 3), (16, "11:30", "전체염색", 2)]:
    add(d, s, svc, "김민지", a)

customers = []
for n in names:
    mine = sorted(r["date"] for r in res if r["customerId"] == cid[n])
    c = {"id": cid[n], "name": n, "tel": f"010{1100 + cid[n]*37:04d}{2300 + cid[n]*11:04d}",
         "points": rnd.choice([0, 0, 0, 1200, 5000, 8200]), "firstVisitDate": mine[0] if mine else D(0)}
    if n == "이서연":
        c["memoTags"] = [{"text": "두피 민감", "color": "#E5484D"}, {"text": "조용한 시술 선호", "color": "#2E7D32"}]
        c["points"] = 0
    if n == "김민지":
        c["memoTags"] = [{"text": "뿌리볼륨 선호", "color": "#2D7FF9"}]
    customers.append(c)

base.update(
    storeName="헤어살롱 봄",
    services=[{"name": n, "durationMinutes": m, "category": c, "price": p} for n, m, c, p in services],
    assignees=[{"id": i, "name": n, "color": col, "schedule": sched} for i, n, col in assignees],
    customers=customers, reservations=res,
)
json.dump(base, open(sys.argv[2], "w"), ensure_ascii=False, indent=1)
new_in_30 = sum(1 for c in customers if c["firstVisitDate"] >= D(-30))
assert new_in_30 >= 1, "매출 신규 고객 0명이면 안 됨"
print(f"customers={len(customers)} reservations={len(res)} new_in_30={new_in_30}")
