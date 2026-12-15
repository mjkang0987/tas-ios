import SwiftUI

/// 그 날 예약 손님에게 전날 안내(`remind`)를 차례로 보내는 목록 — 웹 `NoticeListLayer`.
/// 날짜를 받는다: 내일(전날 저녁 알림·알림 종), 오늘(당일 아침 알림)이 같은 화면을 쓴다.
/// 오늘이면 시작 전 예약만 보이고(웹 `morningTargets`), 글의 '내일'은 '오늘'로 바꿔 채운다.
/// 예약은 캘린더가 받은 값을 본다(보냄 표시가 바뀌면 캘린더가 그 예약만 고쳐 이 목록도 따라간다).
struct NoticeListView: View {
    let date: String
    let viewModel: CalendarViewModel

    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var toast: Toast?
    @State private var loadFailed = false
    @State private var loaded = false
    @State private var undoTarget: Reservation?

    private var title: String {
        let today = KST.dayKey.string(from: Date())
        if date == RemindList.addDays(today, 1) { return "내일 예약 안내" }
        if date == today { return "오늘 예약 안내" }
        return "예약 안내"
    }

    var body: some View {
        let customers = viewModel.state.value?.customersById ?? [:]
        // 오늘이면 아침 알림과 같은 기준(시작한 예약은 빠진다). 열려 있는 동안엔 다시 그릴 때의 시각
        let isToday = date == KST.dayKey.string(from: Date())
        let targets = isToday
            ? RemindList.morningTargets(viewModel.allReservations, on: date, customers: customers, after: RemindList.clock(Date()))
            : RemindList.targets(viewModel.allReservations, on: date, customers: customers)
        let progress = RemindList.progress(targets)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !loaded {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
                    } else if loadFailed {
                        Text("예약을 불러오지 못했어요. 닫았다가 다시 열어 주세요.")
                            .font(.tasSmall).foregroundStyle(Color.textSecondary)
                    } else {
                        Text("**\(progress.total)건** 중 **\(progress.sent)건** 보냄")
                            .font(.tasMedium).foregroundStyle(Color.textPrimary)
                            .padding(.bottom, 6)
                        Text("줄마다 문자나 카카오톡을 누르면 전날 안내 글이 채워져요.\(isToday ? " 오늘 예약이라 글의 '내일'은 '오늘'로 바꿔 채워요." : "") 문자는 휴대폰 요금제의 문자 한도를 쓰고, 한꺼번에 많이 보내면 통신사가 스팸으로 볼 수 있어요.")
                            .font(.tasSmall).foregroundStyle(Color.textTertiary)
                            .padding(.bottom, 12)
                        if targets.isEmpty {
                            Text("보낼 예약이 없어요. 전화번호가 있는 예약만 보여요(네이버 예약은 네이버가 알려요).\(isToday ? " 이미 시작한 예약은 빠져요." : "")")
                                .font(.tasSmall).foregroundStyle(Color.textSecondary)
                        } else {
                            ForEach(Array(targets.enumerated()), id: \.element.id) { index, r in
                                if index > 0 { Divider() }
                                row(r, customer: customers[r.customerId])
                            }
                        }
                    }
                }
                .padding(16)
            }
            .layerHeader(title, subtitle: MessageTemplate.formatDate(date), onClose: { dismiss() })
            .toast($toast)
            .alert("보냄 표시를 지울까요?", isPresented: Binding(get: { undoTarget != nil }, set: { if !$0 { undoTarget = nil } }), presenting: undoTarget) { r in
                Button("취소", role: .cancel) {}
                Button("지우기", role: .destructive) { undo(r) }
            } message: { r in
                Text("\(name(customers[r.customerId]))님 전날 안내 보냄 표시가 지워져요. 손님에게 간 글은 그대로예요.")
            }
        }
        .presentationDetents([.large])
        // 그 날의 달을 받아야 목록이 맞다(캘린더는 받은 달만 들고 있다). 게스트는 기기 전체라 바로
        .task {
            // 그사이 캘린더가 다시 불러오기를 시작하면 취소로 끝난다 — 실패가 아니니 한 번 더 받는다
            do { try await viewModel.ensureMonths([CalendarViewModel.month(of: date)]) } catch is CancellationError {
                do { try await viewModel.ensureMonths([CalendarViewModel.month(of: date)]) } catch { loadFailed = true }
            } catch { loadFailed = true }
            loaded = true
        }
    }

    private func name(_ customer: Customer?) -> String {
        customer.flatMap { $0.name.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0.name } ?? "고객"
    }

    private func row(_ r: Reservation, customer: Customer?) -> some View {
        let name = name(customer)
        let remind = r.noticeSent?[.remind]
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(r.startTime).monospacedDigit()
                    Text(name).lineLimit(1)
                }
                .font(.tasMedium.weight(.semibold)).foregroundStyle(Color.textPrimary)
                if !r.service.isEmpty {
                    Text(r.service).font(.tasSmall).foregroundStyle(Color.textTertiary)
                }
                if let remind {
                    // 좁거나 글자가 크면 '보냄 취소'가 다음 줄로(웹 flex-wrap)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { sentLabel(remind); undoButton(r, name: name) }
                        VStack(alignment: .leading, spacing: 0) { sentLabel(remind); undoButton(r, name: name) }
                    }
                } else if r.noticeSent?[.confirm] == nil {
                    Text("확정 안내도 안 보냄").font(.tasSmall).foregroundStyle(Color.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Button("문자") { sender(r, customer: customer).sms() }
                    .buttonStyle(.action())
                    .accessibilityLabel("\(name)에게 문자 보내기")
                Button("카톡") { sender(r, customer: customer).kakao() }
                    .buttonStyle(.action())
                    .accessibilityLabel("\(name)에게 카카오톡 보내기")
            }
            .fixedSize()
        }
        .padding(.vertical, 10)
    }

    private func sentLabel(_ entry: NoticeSentEntry) -> some View {
        Text("보냄 ✓ \(NoticeSent.timeLabel(entry.at))").font(.tasSmall).foregroundStyle(Color.successText)
    }

    private func undoButton(_ r: Reservation, name: String) -> some View {
        Button { undoTarget = r } label: {
            Text("보냄 취소").font(.tasSmall).underline().frame(minHeight: 44).contentShape(Rectangle())
        }
        .foregroundStyle(Color.textSecondary)
        .accessibilityLabel("\(name) 전날 안내 보냄 취소")
    }

    /// 보내기 창과 같은 길 — 전날 안내 문구를 이 예약 값으로 채워 보낸다.
    private func sender(_ r: Reservation, customer: Customer?) -> MessageSend {
        let store = session.currentStore
        let assignee = r.assigneeId.flatMap { viewModel.state.value?.assigneesById[$0] }?.name
        let template = RemindList.remindTextForDay(MessageTemplate.template(store?.messageTemplates, .remind),
                                                   date: r.date, today: KST.dayKey.string(from: Date()))
        let text = MessageTemplate.fill(template,
                                        values: MessageTemplate.values(reservation: r, customer: customer, assigneeName: assignee, store: store))
        return MessageSend(reservationId: r.id, kind: .remind, tel: customer?.tel.trimmingCharacters(in: .whitespaces) ?? "", text: text) { toast = $0 }
    }

    private func undo(_ r: Reservation) {
        Task {
            do {
                try await TASService().setNoticeSent(id: r.id, kind: .remind, via: nil)
                toast = Toast(text: "전날 안내 보냄 표시를 지웠어요.")
            } catch {
                toast = Toast(text: "보냄 표시를 저장하지 못했어요. 다시 시도해 주세요.", kind: .error)
            }
        }
    }
}
