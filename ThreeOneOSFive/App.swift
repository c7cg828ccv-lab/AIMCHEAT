import SwiftUI
import UIKit

// AIMCHEAT — Native SwiftUI interface conversion
// iOS 16+ | UI toggles are visual-only and do not modify games or device behavior.

@main
struct AIMCHEATApp: App {
    var body: some Scene { WindowGroup { AIMCHEATRootView() } }
}

private enum Palette {
    static let bg = Color(red: 13/255, green: 12/255, blue: 18/255)
    static let panel = Color(red: 27/255, green: 25/255, blue: 34/255)
    static let panel2 = Color(red: 35/255, green: 32/255, blue: 44/255)
    static let line = Color.white.opacity(0.075)
    static let muted = Color(red: 165/255, green: 157/255, blue: 178/255)
    static let violet = Color(red: 167/255, green: 122/255, blue: 245/255)
}

private struct KeyRecord: Decodable {
    let key: String?
    let status: String?
    let expiresAt: String?
    let expiredAt: String?
    let usedDevices: UsedDevices?
    let isCurrentDevice: Bool?
    enum CodingKeys: String, CodingKey { case key, status, expiresAt, expiredAt, usedDevices, isCurrentDevice }
    enum UsedDevices: Decodable { case count(Int), list([String])
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let n = try? c.decode(Int.self) { self = .count(n) }
            else if let a = try? c.decode([String].self) { self = .list(a) }
            else { self = .list([]) }
        }
    }
}

@MainActor final class AppState: ObservableObject {
    @Published var loggedIn = false
    @Published var keyText = ""
    @Published var errorText = ""
    @Published var checking = false
    @Published var selectedTab = 0
    @Published var featureStates: [String: Bool] = [:]
    @Published var accentName = "Tím"
    @Published var motion = true
    @Published var glow = true
    @Published var largeText = false
    @Published var rememberKey = true
    @Published var verifyOnOpen = true
    @Published var savedKey = UserDefaults.standard.string(forKey: "aimcheat_saved_key") ?? ""
    @Published var toast = ""
    private var toastTask: Task<Void, Never>?

    let features = ["Aim Cheat", "Aim Neck", "Aim Neck Anten", "Nhẹ Tâm", "Aimlock V1", "Aimlock Anten", "Aim Body", "Aim Magic", "Aim Drag", "Aim R8", "Nhẹ Tâm Anten", "Aimlock V2", "Aim Cân Check", "Aim Bot - Tay Dài", "Reset Acc Khách", "AIM KÍN CHỐNG TỐ CÁO"]
    let deviceID: String = {
        let key = "aimcheat_device_id_native"
        if let value = UserDefaults.standard.string(forKey: key) { return value }
        let value = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        UserDefaults.standard.set(value, forKey: key)
        return value
    }()
    let apiURL = URL(string: "https://6b08451558419b87a4396d6d.mockapi.io/api/key/key")!

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { try? await Task.sleep(nanoseconds: 2_000_000_000); if !Task.isCancelled { toast = "" } }
    }
    func login() async {
        let key = keyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { errorText = "Vui lòng nhập key."; return }
        checking = true; errorText = ""
        defer { checking = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: apiURL)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw LoginError.server }
            let rows = try JSONDecoder().decode([KeyRecord].self, from: data)
            guard let record = rows.first(where: { $0.key == key }) else { throw LoginError.invalid }
            if let status = record.status, status != "active", status != "true" { throw LoginError.disabled }
            let expiryText = record.expiresAt ?? record.expiredAt
            if let expiryText, let expiry = parseDate(expiryText), Date() > expiry { throw LoginError.expired }
            if let used = record.usedDevices {
                switch used {
                case .count(let n): if n >= 1 && record.isCurrentDevice != true { throw LoginError.device }
                case .list(let list): if !list.contains(deviceID) && list.count >= 1 { throw LoginError.device }
                }
            }
            loggedIn = true; selectedTab = 0
            if rememberKey { savedKey = key; UserDefaults.standard.set(key, forKey: "aimcheat_saved_key") }
        } catch let error as LoginError { errorText = error.localizedDescription }
        catch { errorText = "Không thể kết nối máy chủ. Vui lòng thử lại khi có mạng." }
    }
    private func parseDate(_ string: String) -> Date? {
        let iso = ISO8601DateFormatter(); if let d = iso.date(from: string) { return d }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"; if let d = f.date(from: string) { return d }
        f.dateFormat = "yyyy-MM-dd"; return f.date(from: string)
    }
    func logout() { loggedIn = false; keyText = ""; if !rememberKey { UserDefaults.standard.removeObject(forKey: "aimcheat_saved_key"); savedKey = "" } }
    func resetSettings() { accentName = "Tím"; motion = true; glow = true; largeText = false; rememberKey = true; verifyOnOpen = true; showToast("Đã khôi phục mặc định") }
    var accent: Color { switch accentName { case "Xanh dương": return .blue; case "Xanh lục": return .green; case "Hồng": return .pink; default: return Palette.violet } }
}
private enum LoginError: LocalizedError {
    case server, invalid, disabled, expired, device
    var errorDescription: String? { switch self { case .server: return "Máy chủ trả về lỗi."; case .invalid: return "Key không tồn tại hoặc đã bị xóa!"; case .disabled: return "Key đã bị vô hiệu hóa!"; case .expired: return "Key đã hết hạn!"; case .device: return "Key này đã được đăng nhập trên thiết bị khác!" } }
}

struct AIMCHEATRootView: View {
    @StateObject private var state = AppState()
    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            if state.loggedIn { MainAppView(state: state) } else { LoginView(state: state) }
            if !state.toast.isEmpty { VStack { Spacer(); Text(state.toast).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 18).padding(.vertical, 12).background(Palette.panel2).overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.line)).clipShape(RoundedRectangle(cornerRadius: 14)).padding(.bottom, 20) } .transition(.move(edge: .bottom).combined(with: .opacity)) }
        }.preferredColorScheme(.dark)
    }
}

struct LoginView: View {
    @ObservedObject var state: AppState
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Spacer(minLength: 35)
                ZStack { RoundedRectangle(cornerRadius: 25).fill(Palette.panel2).frame(width: 88, height: 88); Image(systemName: "bolt.fill").font(.system(size: 35, weight: .bold)).foregroundStyle(state.accent) }
                VStack(spacing: 6) { Text("AIMCHEAT").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(state.accent); Text("Ứng dụng quản lý · iOS").font(.system(size: 13)).foregroundStyle(Palette.muted) }
                VStack(spacing: 18) {
                    HStack(spacing: 8) { ForEach(["1 NGÀY", "7 NGÀY", "30 NGÀY", "VĨNH VIỄN"], id: \.self) { item in Text(item).font(.system(size: 9, weight: .bold)).padding(.horizontal, 10).padding(.vertical, 7).background(state.accent.opacity(0.13)).foregroundStyle(state.accent).clipShape(Capsule()) } }
                    VStack(alignment: .leading, spacing: 8) { Text("KEY ĐĂNG NHẬP").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.muted); HStack { TextField("Nhập key của bạn", text: $state.keyText).textInputAutocapitalization(.never).autocorrectionDisabled().font(.system(size: 15, weight: .semibold)); Button { if let clip = UIPasteboard.general.string { state.keyText = clip; state.showToast("Đã dán nội dung") } } label: { Text("DÁN").font(.system(size: 12, weight: .bold)).foregroundStyle(state.accent) } }.padding(15).background(Palette.bg).overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.line)).clipShape(RoundedRectangle(cornerRadius: 12)) }
                    Button { Task { await state.login() } } label: { HStack { if state.checking { ProgressView().tint(.white) }; Text(state.checking ? "ĐANG KIỂM TRA" : "ĐĂNG NHẬP").font(.system(size: 14, weight: .bold)) }.frame(maxWidth: .infinity).padding(15).background(state.accent.gradient).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 12)) }.disabled(state.checking)
                    if !state.errorText.isEmpty { Text(state.errorText).font(.system(size: 12, weight: .semibold)).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading) }
                }.padding(20).background(Palette.panel).overlay(RoundedRectangle(cornerRadius: 21).stroke(Palette.line)).clipShape(RoundedRectangle(cornerRadius: 21))
                VStack(alignment: .leading, spacing: 12) { Text("HỖ TRỢ").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.muted); ContactLink(title: "Zalo Admin", detail: "Liên hệ hỗ trợ", icon: "message.fill", color: .blue, url: "http://zalo.me/84976457016"); ContactLink(title: "Telegram", detail: "@zinzxova", icon: "paperplane.fill", color: .cyan, url: "https://t.me/zinzxova") }.padding(16).background(Palette.panel).overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.line)).clipShape(RoundedRectangle(cornerRadius: 18))
                Spacer(minLength: 24)
            }.padding(.horizontal, 22).padding(.bottom, 28)
        }.scrollIndicators(.hidden)
    }
}

struct ContactLink: View { let title: String; let detail: String; let icon: String; let color: Color; let url: String
    var body: some View { Link(destination: URL(string: url)!) { HStack { Image(systemName: icon).foregroundStyle(color).frame(width: 35, height: 35).background(color.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 10)); VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 14, weight: .semibold)); Text(detail).font(.system(size: 11)).foregroundStyle(Palette.muted) }; Spacer(); Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(Palette.muted) }.padding(.vertical, 4) } } }

struct MainAppView: View {
    @ObservedObject var state: AppState
    var body: some View {
        VStack(spacing: 0) {
            HStack { VStack(alignment: .leading, spacing: 4) { Text("AIMCHEAT").font(.system(size: 18, weight: .black, design: .rounded)); Text("Ứng dụng quản lý · iOS").font(.system(size: 11)).foregroundStyle(Palette.muted) }; Spacer(); Label("ONLINE", systemImage: "circle.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.green).padding(9).background(.green.opacity(0.08)).clipShape(Capsule()) }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 18)
            TabView(selection: $state.selectedTab) {
                HomeTab(state: state).tag(0).tabItem { Label("Trang chủ", systemImage: "house") }
                FeatureTab(state: state).tag(1).tabItem { Label("Chức năng", systemImage: "square.grid.2x2") }
                SettingsTab(state: state).tag(2).tabItem { Label("Cài đặt", systemImage: "gearshape") }
                AboutTab(state: state).tag(3).tabItem { Label("Thông tin", systemImage: "info.circle") }
            }.tint(state.accent)
        }
    }
}

struct HomeTab: View { @ObservedObject var state: AppState
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 16) { VStack(alignment: .leading, spacing: 10) { Text("Không gian ứng dụng").font(.system(size: 23, weight: .bold)); Text("Quản lý phiên và tùy chỉnh giao diện trong một nơi.").font(.system(size: 13)).foregroundStyle(Palette.muted); HStack { Label("Sẵn sàng", systemImage: "checkmark.circle.fill").foregroundStyle(.green); Spacer(); Text("UI · 2.5.3+").foregroundStyle(Palette.muted) }.font(.system(size: 11, weight: .medium)).padding(.top, 8) }.padding(18).background(Palette.panel).overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.line)).clipShape(RoundedRectangle(cornerRadius: 20))
            HStack(spacing: 12) { StatTile(title: "GIAO DIỆN", value: "Premium Dark", icon: "moon.stars"); StatTile(title: "TRẠNG THÁI", value: "Sẵn sàng", icon: "checkmark.shield") }
            Button { state.selectedTab = 1 } label: { HStack { VStack(alignment: .leading, spacing: 5) { Text("Danh sách chức năng").font(.system(size: 15, weight: .semibold)); Text("Mở bảng điều khiển giao diện").font(.system(size: 11)).foregroundStyle(Palette.muted) }; Spacer(); Image(systemName: "chevron.right").foregroundStyle(state.accent) }.padding(16).background(Palette.panel).clipShape(RoundedRectangle(cornerRadius: 17)) }
        }.padding(18) }.scrollIndicators(.hidden) }
}
struct StatTile: View { let title: String; let value: String; let icon: String; var body: some View { VStack(alignment: .leading, spacing: 10) { Image(systemName: icon).foregroundStyle(Palette.violet); Text(title).font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.muted); Text(value).font(.system(size: 13, weight: .semibold)) }.frame(maxWidth: .infinity, alignment: .leading).padding(15).background(Palette.panel).clipShape(RoundedRectangle(cornerRadius: 16)) } }

struct FeatureTab: View { @ObservedObject var state: AppState
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 12) { Text("Chức năng").font(.system(size: 22, weight: .bold)); Text("Các công tắc bên dưới chỉ là trạng thái giao diện minh họa.").font(.system(size: 12)).foregroundStyle(Palette.muted); ForEach(state.features, id: \.self) { feature in Toggle(isOn: Binding(get: { state.featureStates[feature] ?? false }, set: { state.featureStates[feature] = $0 })) { Text(feature).font(.system(size: 13, weight: .medium)) }.tint(state.accent).padding(14).background(Palette.panel).overlay(RoundedRectangle(cornerRadius: 15).stroke(feature == "AIM KÍN CHỐNG TỐ CÁO" ? Color.red.opacity(0.3) : Palette.line)).clipShape(RoundedRectangle(cornerRadius: 15)) } }.padding(18) }.scrollIndicators(.hidden) }
}

struct SettingsTab: View { @ObservedObject var state: AppState
    var body: some View { Form { Section("Giao diện") { Picker("Màu chủ đạo", selection: $state.accentName) { Text("Tím").tag("Tím"); Text("Xanh dương").tag("Xanh dương"); Text("Xanh lục").tag("Xanh lục"); Text("Hồng").tag("Hồng") }; Toggle("Hiệu ứng chuyển cảnh", isOn: $state.motion); Toggle("Hiệu ứng nền", isOn: $state.glow); Toggle("Cỡ chữ lớn", isOn: $state.largeText) }
        Section("Key & phiên") { Toggle("Giữ phiên đăng nhập", isOn: $state.rememberKey); Toggle("Kiểm tra key khi mở", isOn: $state.verifyOnOpen); HStack { Text("ID thiết bị"); Spacer(); Text(state.deviceID.prefix(12) + "…").font(.caption.monospaced()).foregroundStyle(.secondary); Button("Copy") { UIPasteboard.general.string = state.deviceID; state.showToast("Đã sao chép ID") } }; Button("Đăng xuất key", role: .destructive) { state.logout() } }
        Section("Thiết bị & ứng dụng") { HStack { Text("Thiết bị"); Spacer(); Text(UIDevice.current.model).foregroundStyle(.secondary) }; HStack { Text("Hệ điều hành"); Spacer(); Text("iOS \(UIDevice.current.systemVersion)").foregroundStyle(.secondary) }; HStack { Text("Phiên bản giao diện"); Spacer(); Text("SwiftUI · Native").foregroundStyle(.secondary) }; Button("Đặt lại thiết lập", role: .destructive) { state.resetSettings() } }
    }.scrollContentBackground(.hidden).background(Palette.bg).font(state.largeText ? .system(size: 17) : .body) }
}
struct AboutTab: View { @ObservedObject var state: AppState
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 14) { Text("Thông tin").font(.system(size: 22, weight: .bold)); infoCard("AIMCHEAT", "Giao diện native SwiftUI cho iOS", icon: "app.fill"); infoCard("Bản dựng", "SwiftUI · iOS 16+ · Native", icon: "hammer.fill"); infoCard("Hỗ trợ", "Liên hệ quản trị viên qua Zalo hoặc Telegram", icon: "person.crop.circle.fill"); ContactLink(title: "Zalo Admin", detail: "Liên hệ hỗ trợ", icon: "message.fill", color: .blue, url: "http://zalo.me/84976457016").padding(14).background(Palette.panel).clipShape(RoundedRectangle(cornerRadius: 15)); ContactLink(title: "Telegram", detail: "@zinzxova", icon: "paperplane.fill", color: .cyan, url: "https://t.me/zinzxova").padding(14).background(Palette.panel).clipShape(RoundedRectangle(cornerRadius: 15)); Text("Các bảng điều khiển và công tắc trong bản giao diện này chỉ mô phỏng tương tác UI, không tác động đến game, dữ liệu game hoặc cơ chế chống gian lận.").font(.system(size: 11)).foregroundStyle(Palette.muted).padding(.top, 6) }.padding(18) }.scrollIndicators(.hidden) }
    private func infoCard(_ title: String, _ detail: String, icon: String) -> some View { HStack { Image(systemName: icon).foregroundStyle(state.accent).frame(width: 38, height: 38).background(state.accent.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 11)); VStack(alignment: .leading, spacing: 4) { Text(title).font(.system(size: 14, weight: .semibold)); Text(detail).font(.system(size: 11)).foregroundStyle(Palette.muted) } }.padding(15).background(Palette.panel).clipShape(RoundedRectangle(cornerRadius: 15)) } }
