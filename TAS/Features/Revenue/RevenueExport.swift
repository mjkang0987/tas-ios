import SwiftUI
import UniformTypeIdentifiers

/// 매출 내려받기 — 웹 `utils/revenue-export.ts` `exportRevenueToExcel` 과 같은 칸·같은 행.
/// shortcut: 웹은 xlsx, 앱은 CSV(엑셀이 그대로 연다). xlsx 가 꼭 필요해지면 그때 라이브러리를 붙인다.
enum RevenueExport {
    private static let statusLabels: [ReservationStatus: String] = [
        .active: "예약", .completed: "완료", .cancelled: "취소", .noshow: "노쇼", .requested: "신청",
    ]

    /// 날짜 내림차순(웹과 같다), 같은 날은 시작 시각 차례.
    static func csv(
        targets: [Reservation],
        customerName: (Int) -> String,
        assigneeName: (Int) -> String,
        amount: (Reservation) -> Int,
        labels: StoreLabels
    ) -> String {
        let header = ["날짜", "요일", "시간", "고객명", labels.service, labels.assignee, "금액", "결제수단", "상태", "예약경로"]
        var lines: [[String]] = [header]
        let sorted = targets.sorted { $0.date != $1.date ? $0.date > $1.date : $0.startTime < $1.startTime }
        for r in sorted {
            let assignee: String = r.assigneeId.map(assigneeName) ?? ""
            let status: String = statusLabels[r.status ?? .active] ?? ""
            // 사람이 적은 글(고객명·시술·담당자·결제)은 수식으로 읽히지 않게 — 금액은 숫자 그대로
            let line: [String] = [
                r.date, weekday(r.date), "\(r.startTime)~\(r.endTime)", plain(customerName(r.customerId)), plain(r.service),
                plain(assignee), String(amount(r)), plain(payment(r)), status, r.channel?.rawValue ?? "",
            ]
            lines.append(line)
        }
        return lines.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n")
    }

    private static func weekday(_ date: String) -> String {
        guard let d = KST.dayKey.date(from: date) else { return "" }
        return KST.calendarWeekdayLabels[KST.calendar.component(.weekday, from: d) - 1]
    }

    /// 웹 formatPayment — 나눠 낸 내역이 있으면 '카드 30,000원, 현금 10,000원'.
    private static func payment(_ r: Reservation) -> String {
        if let entries = r.paymentEntries, !entries.isEmpty {
            return entries.map { "\($0.method.rawValue) \(formatWon($0.amount))" }.joined(separator: ", ")
        }
        return r.paymentMethod?.rawValue ?? ""
    }

    /// CSV 수식 주입 막기(OWASP) — `= + - @` 나 탭·CR 로 시작하면 앞에 ' 를 붙여 엑셀이 글로 읽게 한다.
    static func plain(_ text: String) -> String {
        guard let first = text.first, "=+-@\t\r".contains(first) else { return text }
        return "'" + text
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

/// 공유 시트로 넘기는 파일 — 누를 때 만든다(그리기마다 파일을 쓰지 않게).
struct RevenueCSVFile: Transferable {
    let fileName: String
    let make: () -> String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            let url = FileManager.default.temporaryDirectory.appending(path: file.fileName)
            // BOM — 엑셀이 한글을 UTF-8 로 읽게
            try ("\u{FEFF}" + file.make()).write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}
