import SwiftUI
import MapKit
import CoreLocation

/// Coordinates rounded to a ~550 m grid: a neighbourhood, never an address (same as Android).
func fuzzCoordinate(_ v: Double) -> Double { (v * 200).rounded() / 200 }

func messageCoordinate(_ m: Message?) -> CLLocationCoordinate2D? {
    guard let lat = m?.latitude.flatMap(Double.init), let lon = m?.longitude.flatMap(Double.init),
          lat.isFinite, lon.isFinite, !(lat == 0 && lon == 0) else { return nil }
    return CLLocationCoordinate2D(latitude: fuzzCoordinate(lat), longitude: fuzzCoordinate(lon))
}

/// "District, City" from the fuzzed coordinates with Apple's geocoder (Android used bigdatacloud),
/// else the city/country the website stored, else "approximate area".
func approximateLocation(for m: Message) async -> String {
    let fallback = [m.city, m.country].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", ")
    let generic = fallback.isEmpty ? LanguageManager.current.ui.approxArea : fallback
    guard let c = messageCoordinate(m) else { return generic }
    let marks = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.latitude, longitude: c.longitude),
                                                               preferredLocale: appLocale())
    guard let p = marks?.first else { return generic }
    let city = p.locality ?? p.administrativeArea ?? ""
    let district = p.subLocality ?? ""
    if !district.isEmpty, !city.isEmpty, district.lowercased() != city.lowercased() { return "\(district), \(city)" }
    if !district.isEmpty { return district }
    if !city.isEmpty { return city }
    return generic
}

// MARK: - Map

/// Dark MapKit map centred on the fuzzed point, with a soft radius circle and a pulsing dot.
struct InsightsMap: UIViewRepresentable {
    let coordinate: CLLocationCoordinate2D
    var interactive: Bool

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.overrideUserInterfaceStyle = .dark
        map.delegate = context.coordinator
        map.isZoomEnabled = interactive; map.isScrollEnabled = interactive
        map.isRotateEnabled = false; map.isPitchEnabled = false
        map.showsCompass = false
        map.pointOfInterestFilter = .excludingAll
        map.setRegion(MKCoordinateRegion(center: coordinate, latitudinalMeters: interactive ? 3500 : 2600,
                                         longitudinalMeters: interactive ? 3500 : 2600), animated: false)
        map.addOverlay(MKCircle(center: coordinate, radius: 550))
        let pin = MKPointAnnotation(); pin.coordinate = coordinate
        map.addAnnotation(pin)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let r = MKCircleRenderer(overlay: overlay)
            r.fillColor = UIColor(red: 1, green: 0.17, blue: 0.22, alpha: 0.16)
            r.strokeColor = UIColor(red: 1, green: 0.17, blue: 0.22, alpha: 0.55)
            r.lineWidth = 1.5
            return r
        }
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let v = MKAnnotationView(annotation: annotation, reuseIdentifier: "pulse")
            v.frame = CGRect(x: 0, y: 0, width: 18, height: 18)
            let dot = CALayer()
            dot.frame = v.bounds; dot.cornerRadius = 9
            dot.backgroundColor = UIColor(red: 1, green: 0.17, blue: 0.22, alpha: 1).cgColor
            dot.borderColor = UIColor.white.cgColor; dot.borderWidth = 3
            let ring = CALayer()
            ring.frame = v.bounds; ring.cornerRadius = 9
            ring.backgroundColor = UIColor(red: 1, green: 0.17, blue: 0.22, alpha: 0.5).cgColor
            let scale = CABasicAnimation(keyPath: "transform.scale"); scale.fromValue = 1; scale.toValue = 3.4
            let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 0.8; fade.toValue = 0
            let group = CAAnimationGroup(); group.animations = [scale, fade]
            group.duration = 1.6; group.repeatCount = .infinity
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ring.add(group, forKey: "pulse")
            v.layer.addSublayer(ring); v.layer.addSublayer(dot)
            return v
        }
    }
}

struct FullScreenMap: View {
    let coordinate: CLLocationCoordinate2D
    let title: String
    let onClose: () -> Void
    @ObservedObject private var L = LanguageManager.shared

    var body: some View {
        ZStack(alignment: .top) {
            InsightsMap(coordinate: coordinate, interactive: true).ignoresSafeArea()
            HStack {
                Button(action: onClose) {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold))
                        Text(L.texts.strings.goBack).font(.outfit(size: 14, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.75)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(TbhPalette.red).frame(width: 7, height: 7)
                    Text(title).font(.outfit(size: 13, weight: .bold)).foregroundColor(.white).lineLimit(1)
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Capsule().fill(Color.black.opacity(0.75)))
                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
        .background(Color(hex: 0x121214).ignoresSafeArea())
    }
}

// MARK: - Sheet content

/// TBH Plus sender insights (Android SenderInsightsSheet).
struct SenderInsightsContent: View {
    let message: Message?
    let approxLocation: String
    let senderCount: Int
    let senderUser: SenderInsightUser?
    let onClose: () -> Void
    let onStartChat: (String?) -> Void
    @ObservedObject private var L = LanguageManager.shared
    @Environment(\.tbh) private var c
    @State private var fullMap = false
    @State private var shown = false

    var body: some View {
        let s = L.texts.strings
        let ui = L.texts.ui
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                TbhBackButton(action: onClose)
                Text(s.senderInsights).font(.outfit(size: 22, weight: .extraBold)).foregroundColor(c.textPrimary).padding(.top, 2)
                Text(s.approximateInfo).font(.outfit(size: 13)).foregroundColor(c.textTertiary).padding(.bottom, 10)

                if let name = senderUser?.username, !name.isEmpty {
                    let hints = letterHints(for: name)
                    card(0) {
                        label(s.nameBeginsBetween)
                        Text("The name of the sender begins between these letters: \(hints.joined(separator: ", "))")
                            .font(.outfit(size: 15, weight: .bold)).foregroundColor(c.textPrimary)
                        HStack(spacing: 8) {
                            ForEach(Array(hints.enumerated()), id: \.offset) { i, ch in
                                Text(ch).font(.system(size: 15, weight: .heavy, design: .monospaced))
                                    .foregroundColor(c.onPrimaryButton)
                                    .padding(.horizontal, 14).padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(c.primaryButton))
                                    .scaleEffect(shown ? 1 : 0.3).opacity(shown ? 1 : 0)
                                    .animation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.15 + Double(i) * 0.08), value: shown)
                            }
                        }
                        .padding(.top, 6)
                    }
                }
                card(1) {
                    label(s.location)
                    Text(approxLocation).font(.outfit(size: 17, weight: .bold)).foregroundColor(c.textPrimary)
                    Text(s.approximateInfo).font(.outfit(size: 12)).foregroundColor(c.textTertiary)
                }
                if !(message?.phone_type ?? "").isEmpty || !(message?.browser_name ?? "").isEmpty {
                    card(2) {
                        label(s.device)
                        Text(message?.phone_type ?? s.notAvailable).font(.outfit(size: 16, weight: .bold)).foregroundColor(c.textPrimary)
                        if let b = message?.browser_name, !b.isEmpty {
                            Text(b).font(.outfit(size: 12)).foregroundColor(c.textTertiary)
                        }
                    }
                }
                if let sent = formatSentTime(message?.created_at) {
                    card(3) {
                        label(ui.sentAt)
                        Text(sent).font(.outfit(size: 16, weight: .bold)).foregroundColor(c.textPrimary)
                    }
                }
                if let lang = formatSenderLanguage(message?.sender_language) {
                    card(4) {
                        label(ui.phoneLanguage)
                        Text(lang).font(.outfit(size: 16, weight: .bold)).foregroundColor(c.textPrimary)
                    }
                }
                card(5) {
                    label(s.messagesFromThisSender)
                    Text("\(senderCount)").font(.outfit(size: 26, weight: .extraBold)).foregroundColor(c.textPrimary)
                }

                mapTile.padding(.top, 4)

                TbhPrimaryButton(s.chatWithThem, height: 52, font: .outfit(size: 15, weight: .bold)) {
                    onStartChat(senderUser?.user_id)
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .frame(maxHeight: UIScreen.main.bounds.height * 0.86)
        .onAppear { shown = true }
        .fullScreenCover(isPresented: $fullMap) {
            FullScreenMap(coordinate: mapCoordinate, title: approxLocation) { fullMap = false }
        }
    }

    /// Abidjan when the message has no coordinates (Android default).
    private var mapCoordinate: CLLocationCoordinate2D {
        messageCoordinate(message) ?? CLLocationCoordinate2D(latitude: 5.3544, longitude: -4.0016)
    }

    private var mapTile: some View {
        let s = L.texts.strings
        return VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                InsightsMap(coordinate: mapCoordinate, interactive: false)
                    .allowsHitTesting(false)
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 10, weight: .bold))
                    Text(s.tapToFullscreen).font(.outfit(size: 10, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.65)))
                .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                .padding(10)
            }
            .aspectRatio(1, contentMode: .fit)
            .background(Color(hex: 0x121214))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .contentShape(Rectangle())
            .onTapGesture { Haptics.tap(); fullMap = true }

            Button { Haptics.tap(); fullMap = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 12, weight: .semibold))
                    Text(s.tapToFullscreen).font(.outfit(size: 12, weight: .semiBold))
                }
                .foregroundColor(c.textTertiary)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func label(_ t: String) -> some View {
        Text(t.uppercased()).font(.outfit(size: 10, weight: .semiBold)).kerning(1).foregroundColor(c.textTertiary)
    }

    private func card<Content: View>(_ i: Int, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.surfaceVariant))
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 18)
            .animation(.spring(response: 0.5, dampingFraction: 0.82).delay(Double(i) * 0.05), value: shown)
    }

    /// The real first letter plus two others, picked the same way every time for a name.
    private func letterHints(for name: String) -> [String] {
        let actual = name.first(where: { $0.isLetter }).map { Character($0.uppercased()) } ?? "A"
        var pool = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".filter { $0 != actual }.map { $0 }
        var seed = name.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        var picks: [Character] = []
        for _ in 0..<2 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            picks.append(pool.remove(at: Int(seed >> 33) % pool.count))
        }
        return (picks + [actual]).sorted().map(String.init)
    }
}
