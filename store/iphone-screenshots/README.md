# App Store iPhone 스크린샷

- 칸: iPhone 6.9" 디스플레이 (App Store Connect 필수 칸, 작은 iPhone 은 이것을 줄여 씀)
- 크기: 1320×2868 세로, PNG, 알파 채널 없음
- 기기: iPhone 17 Pro Max 시뮬레이터(iOS 26.5), 상태 막대 9:41(`xcrun simctl status_bar override`)
- 데이터: 지어낸 매장 '헤어살롱 봄'(담당자 민호·지수·하린, 고객 16명), 게스트 DB 에 심어 캡처. 실제 고객 정보 없음.
  시드는 `store/make_store_seed.py`로 만든다(날짜는 찍는 날 KST 기준, 난수 고정).
  `python3 store/make_store_seed.py TASTests/Fixtures/guest-seed.json seed.json $(TZ=Asia/Seoul date +%F)` →
  앱 컨테이너 `Documents/takeaseat.local-db.v1.json`에 넣고 실행.
- 순서는 `store/ipad-screenshots` 1~6 과 같다.

| # | 파일 | 화면 |
|---|------|------|
| 1 | `1-calendar-day.png` | 캘린더 일 보기 |
| 2 | `2-reservation-detail.png` | 예약 상세 |
| 3 | `3-customers.png` | 고객 명단 |
| 4 | `4-customer-detail.png` | 고객 상세(펼친 행) |
| 5 | `5-revenue.png` | 매출 30일(맨 위 거르기·지표. 휴대폰은 추이 그래프가 일별 목록 아래라 화면에 안 들어옴) |
| 6 | `6-calendar-month-dark.png` | 어두운 모드 월 보기 + 아래 예약 목록 |
