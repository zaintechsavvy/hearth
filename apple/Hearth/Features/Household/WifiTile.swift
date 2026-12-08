import CoreImage.CIFilterBuiltins
import SwiftUI

/// Guest Wi-Fi: the network and the password behind a tap. The large size keeps a QR code on the tile.
struct WifiTile: View {
    let tile: Tile
    let item: (item: WidgetItem, data: GuestWifi)?
    @State private var shown = false

    var body: some View {
        if let wifi = item?.data {
            let text = VStack(alignment: .leading, spacing: 3) {
                Label("Guest Wi-Fi", systemImage: "wifi").font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                Text(wifi.ssid).font(.headline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                PasswordLine(wifi: wifi, shown: $shown)
            }
            Group {
                if tile.size.rows > 1 {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading) {
                                text.fixedSize()
                                Spacer(minLength: 0)
                                Text("Tap to show the code bigger.").font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            WifiCode(wifi: wifi).frame(width: 130)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            text
                            WifiCode(wifi: wifi).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                } else {
                    HStack(spacing: 12) {
                        text
                        Spacer(minLength: 0)
                        Image(systemName: "qrcode").font(.system(size: 17)).frame(width: 38, height: 38).glassEffect(.regular, in: .circle)
                    }
                }
            }
            .padding(tile.size.rows > 1 ? 16 : 14)
            .householdSurface(tile)
        } else {
            SetupTile(tile: tile, symbol: "wifi", title: "Share your guest Wi-Fi", hint: "Network, password, QR code", tone: "#3b82f6")
        }
    }
}

struct PasswordLine: View {
    let wifi: GuestWifi
    @Binding var shown: Bool

    var body: some View {
        if wifi.security == "nopass" {
            Text("No password").font(.subheadline).foregroundStyle(.secondary)
        } else {
            Button {
                Haptics.tick()
                withAnimation(.snappy) { shown.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(shown ? wifi.password : String(repeating: "•", count: min(12, max(8, wifi.password.count))))
                        .font(.subheadline.monospaced()).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.opacity)
                    Image(systemName: shown ? "eye.slash" : "eye").font(.caption)
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(shown ? "Hide password" : "Show password")
        }
    }
}

/// The text a phone camera turns into "join this network", drawn as a QR code.
struct WifiCode: View {
    let wifi: GuestWifi

    var body: some View {
        if let image = Self.image(wifi) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white))
                .accessibilityLabel("QR code to join \(wifi.ssid)")
        }
    }

    static func text(_ wifi: GuestWifi) -> String {
        let escape = { (value: String) in value.replacingOccurrences(of: #"([\\;,:"])"#, with: #"\\$1"#, options: .regularExpression) }
        return "WIFI:T:\(wifi.security);S:\(escape(wifi.ssid));\(wifi.security == "nopass" ? "" : "P:\(escape(wifi.password));")\(wifi.hidden ? "H:true;" : "");"
    }

    static func image(_ wifi: GuestWifi) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text(wifi).utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage, let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct WifiSheet: View {
    let tile: Tile
    let item: (item: WidgetItem, data: GuestWifi)?
    @Environment(HomeStore.self) private var store
    @State private var shown = false

    var body: some View {
        if let wifi = item?.data {
            VStack(spacing: 14) {
                WifiCode(wifi: wifi).frame(maxWidth: 260)
                Text("Point a phone camera at the code, then tap the link that appears.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                VStack(spacing: 2) {
                    Text(wifi.ssid).font(.title3.weight(.semibold))
                    PasswordLine(wifi: wifi, shown: $shown)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(18)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
        }
        SingleItemForm(kind: "wifi", tile: tile, item: item?.item, initial: item?.data ?? GuestWifi(ssid: "", password: "", security: "WPA", hidden: false)) { $wifi in
            InputField(label: "Network name", text: $wifi.ssid, prompt: "Home Guest", limit: 32)
            FieldBox(label: "Security") {
                Picker("Security", selection: $wifi.security) {
                    Text("WPA").tag("WPA")
                    Text("WEP").tag("WEP")
                    Text("None").tag("nopass")
                }
                .pickerStyle(.segmented)
            }
            if wifi.security != "nopass" {
                FieldBox(label: "Password") {
                    SecureField("Password", text: $wifi.password)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
                }
            }
            Toggle("The network is hidden", isOn: $wifi.hidden).font(.subheadline)
        }
    }
}
