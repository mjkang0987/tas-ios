import SwiftUI

extension Binding where Value == Int {
    /// 숫자 칸용 — `Int` 를 그대로 묶으면 칸을 비워도 마지막으로 읽힌 숫자가 남는다(20,000을 지우면 2).
    /// 비우면 0, 0이면 빈 칸(안내 글자).
    var emptyAsZero: Binding<Int?> {
        Binding<Int?>(get: { wrappedValue == 0 ? nil : wrappedValue }, set: { wrappedValue = $0 ?? 0 })
    }
}

/// 웹 formControl — 이름(13, 진회색) 위에 입력칸(높이 36, 1px 옅은 테두리, 6 둥글게).
/// 날짜·시간 고르기처럼 iOS 부품이 자기 모양을 가진 칸은 `bordered: false`로 이름만 붙인다.
/// 이름 없이 칸만 필요하면(결제 줄처럼) `label: nil` — 그때는 입력에 접근성 이름을 직접 붙인다.
struct FormField<Input: View>: View {
    let label: String?
    var bordered = true
    @ViewBuilder let input: Input

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let label {
                Text(label).font(.tasMedium).foregroundStyle(Color.textSecondary)
            }
            if bordered {
                input
                    .font(.tasBody)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.borderLine))
            } else {
                input.font(.tasBody)
            }
        }
    }
}

/// 웹 select처럼 칸 전체가 눌리고 값은 왼쪽, 화살표는 오른쪽 — 고르는 목록은 iOS 메뉴.
/// `FormField` 안에 넣어 테두리를 받는다.
struct SelectMenu<Picker: View>: View {
    let title: String
    let value: String
    @ViewBuilder let picker: Picker

    var body: some View {
        Menu {
            picker
        } label: {
            HStack {
                Text(value).foregroundStyle(Color.primary)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.tasSmall).foregroundStyle(Color.textSecondary)
            }
            .frame(minHeight: 36)
            .expandedTapArea(vertical: 4, horizontal: 0) // 보이는 칸은 36, 누르는 자리는 44
        }
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}
