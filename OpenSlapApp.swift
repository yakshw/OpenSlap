import SwiftUI
import IOKit
import IOKit.hid
import AppKit
import IOKit.ps

// MARK: - Slap Detector Logic
class SlapDetector: ObservableObject {
    @Published var isEnabled: Bool = true
    @Published var slapCount: Int = 0
    
    // Slap Detection State
    private var lastX: Float = 0
    private var lastY: Float = 0
    private var isFirstSample = true
    private var lastSlapTime: TimeInterval = 0
    
    // Configuration
    @Published var threshold: Float {
        didSet { UserDefaults.standard.set(threshold, forKey: "slapThreshold") }
    }
    @Published var cooldown: TimeInterval {
        didSet { UserDefaults.standard.set(cooldown, forKey: "slapCooldown") }
    }
    @Published var isSexyMode: Bool {
        didSet { 
            UserDefaults.standard.set(isSexyMode, forKey: "isSexyMode")
            if isSexyMode { isRandomCustomMode = false }
        }
    }
    @Published var isRandomCustomMode: Bool {
        didSet { 
            UserDefaults.standard.set(isRandomCustomMode, forKey: "isRandomCustomMode")
            if isRandomCustomMode { isSexyMode = false }
        }
    }
    @Published var selectedSound: String {
        didSet { UserDefaults.standard.set(selectedSound, forKey: "selectedSound") }
    }
    
    @Published var isChargingSoundEnabled: Bool {
        didSet { UserDefaults.standard.set(isChargingSoundEnabled, forKey: "isChargingSoundEnabled") }
    }
    @Published var isDischargingSoundEnabled: Bool {
        didSet { UserDefaults.standard.set(isDischargingSoundEnabled, forKey: "isDischargingSoundEnabled") }
    }
    @Published var chargingSound: String {
        didSet { UserDefaults.standard.set(chargingSound, forKey: "chargingSound") }
    }
    @Published var dischargingSound: String {
        didSet { UserDefaults.standard.set(dischargingSound, forKey: "dischargingSound") }
    }
    @Published var volume: Double {
        didSet { UserDefaults.standard.set(volume, forKey: "masterVolume") }
    }
    
    private var powerRunLoopSource: CFRunLoopSource?
    private var lastPowerState: Bool = false
    
    // Available Sounds
    let availableSounds = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]
    
    // Custom Sounds Integration
    let customSoundsURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let url = appSupport.appendingPathComponent("OpenSlap").appendingPathComponent("Sounds")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        return url
    }()
    @Published var customSounds: [String] = []
    
    // Sexy Sounds Integration
    let sexySoundsURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let url = appSupport.appendingPathComponent("OpenSlap").appendingPathComponent("SexySounds")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        return url
    }()
    @Published var sexySounds: [String] = []
    
    private var activeDevices: [IOHIDDevice] = []
    private var reportBuffers: [UnsafeMutablePointer<UInt8>] = []
    
    // Singleton access for the C-callback
    static let shared = SlapDetector()
    
    private init() {
        let savedThreshold = UserDefaults.standard.float(forKey: "slapThreshold")
        self.threshold = savedThreshold > 0 ? savedThreshold : 0.015
        
        let savedCooldown = UserDefaults.standard.double(forKey: "slapCooldown")
        self.cooldown = savedCooldown > 0 ? savedCooldown : 0.2
        
        self.isSexyMode = UserDefaults.standard.bool(forKey: "isSexyMode")
        self.isRandomCustomMode = UserDefaults.standard.bool(forKey: "isRandomCustomMode")
        
        if let savedSound = UserDefaults.standard.string(forKey: "selectedSound") {
            self.selectedSound = savedSound
        } else {
            self.selectedSound = "Frog"
        }
        
        self.isChargingSoundEnabled = UserDefaults.standard.bool(forKey: "isChargingSoundEnabled")
        self.isDischargingSoundEnabled = UserDefaults.standard.bool(forKey: "isDischargingSoundEnabled")
        
        if let savedCSound = UserDefaults.standard.string(forKey: "chargingSound") {
            self.chargingSound = savedCSound
        } else { self.chargingSound = "Hero" }
        
        if let savedDSound = UserDefaults.standard.string(forKey: "dischargingSound") {
            self.dischargingSound = savedDSound
        } else { self.dischargingSound = "Submarine" }
        
        let savedVolume = UserDefaults.standard.double(forKey: "masterVolume")
        self.volume = savedVolume > 0 ? savedVolume : 0.8
        
        loadCustomSounds()
        startListening()
        startPowerObserver()
    }
    
    func isACConnected() -> Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return false
        }
        
        let stateKey = "Power Source State"
        let acValue = "AC Power"
        
        for source in sources {
            if let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] {
                if let state = desc[stateKey] as? String, state == acValue {
                    return true
                }
            }
        }
        return false
    }

    func startPowerObserver() {
        self.lastPowerState = isACConnected()
        
        let callback: IOPowerSourceCallbackType = { context in
            if let context = context {
                let detector = Unmanaged<SlapDetector>.fromOpaque(context).takeUnretainedValue()
                detector.powerSourceChanged()
            }
        }
        
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let loopSource = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            self.powerRunLoopSource = loopSource
            CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
        }
    }

    func powerSourceChanged() {
        let isAC = isACConnected()
        if isAC != lastPowerState {
            if isAC && isChargingSoundEnabled {
                playSound(name: chargingSound)
            } else if !isAC && isDischargingSoundEnabled {
                playSound(name: dischargingSound)
            }
            lastPowerState = isAC
        }
    }
    
    func playSound(name: String) {
        let vol = Float(self.volume)
        DispatchQueue.main.async {
            if self.customSounds.contains(name) {
                let url = self.customSoundsURL.appendingPathComponent(name)
                if let sound = NSSound(contentsOf: url, byReference: false) {
                    sound.volume = vol
                    sound.play()
                } else { NSSound.beep() }
            } else if let sound = NSSound(named: NSSound.Name(name)) {
                sound.volume = vol
                sound.play()
            } else {
                NSSound.beep()
            }
        }
    }
    
    func loadCustomSounds() {
        do {
            let validExtensions = ["mp3", "wav", "aiff", "m4a"]
            
            let files = try FileManager.default.contentsOfDirectory(at: customSoundsURL, includingPropertiesForKeys: nil)
            let soundFiles = files.filter { validExtensions.contains($0.pathExtension.lowercased()) }
            
            let sexyFiles = (try? FileManager.default.contentsOfDirectory(at: sexySoundsURL, includingPropertiesForKeys: nil)) ?? []
            let sexySoundFiles = sexyFiles.filter { validExtensions.contains($0.pathExtension.lowercased()) }
            
            DispatchQueue.main.async {
                self.customSounds = soundFiles.map { $0.lastPathComponent }.sorted()
                self.sexySounds = sexySoundFiles.map { $0.lastPathComponent }.sorted()
            }
        } catch {
            print("Failed to load custom sounds: \(error)")
        }
    }
    
    func playSlapSound() {
        DispatchQueue.main.async {
            self.slapCount += 1
            if self.isSexyMode {
                if !self.sexySounds.isEmpty {
                    let randomSound = self.sexySounds.randomElement()!
                    let url = self.sexySoundsURL.appendingPathComponent(randomSound)
                    if let sound = NSSound(contentsOf: url, byReference: false) {
                        sound.volume = Float(self.volume)
                        sound.play()
                        return
                    }
                }
                NSSound.beep()
            } else if self.isRandomCustomMode {
                if !self.customSounds.isEmpty {
                    let randomSound = self.customSounds.randomElement()!
                    self.playSound(name: randomSound)
                } else {
                    NSSound.beep()
                }
            } else {
                self.playSound(name: self.selectedSound)
            }
        }
    }
    
    func processReport(x: Float, y: Float) {
        guard isEnabled else { return }
        
        if isFirstSample {
            lastX = x
            lastY = y
            isFirstSample = false
            return
        }
        
        let deltaX = abs(x - lastX)
        let deltaY = abs(y - lastY)
        let maxDelta = max(deltaX, deltaY)
        
        if maxDelta > threshold {
            let now = Date().timeIntervalSince1970
            if now - lastSlapTime > cooldown {
                playSlapSound()
                lastSlapTime = now
            }
        }
        
        lastX = x
        lastY = y
    }
    
    private func startListening() {
        // 1. Wake the SPU drivers
        let driverMatching = IOServiceMatching("AppleSPUHIDDriver")
        var driverIterator: io_iterator_t = 0
        var kr = IOServiceGetMatchingServices(kIOMainPortDefault, driverMatching, &driverIterator)
        
        if kr == KERN_SUCCESS {
            var svc = IOIteratorNext(driverIterator)
            while svc != 0 {
                IORegistryEntrySetCFProperty(svc, "SensorPropertyReportingState" as CFString, 1 as CFNumber)
                IORegistryEntrySetCFProperty(svc, "SensorPropertyPowerState" as CFString, 1 as CFNumber)
                IORegistryEntrySetCFProperty(svc, "ReportInterval" as CFString, 2000 as CFNumber)
                IOObjectRelease(svc)
                svc = IOIteratorNext(driverIterator)
            }
            IOObjectRelease(driverIterator)
        }
        
        // 2. Open SPU Devices
        let deviceMatching = IOServiceMatching("AppleSPUHIDDevice")
        var deviceIterator: io_iterator_t = 0
        kr = IOServiceGetMatchingServices(kIOMainPortDefault, deviceMatching, &deviceIterator)
        
        let PAGE_VENDOR: Int = 0xFF00
        let USAGE_ACCEL: Int = 3
        
        let callback: IOHIDReportWithTimeStampCallback = { context, result, sender, type, reportId, report, reportLength, timeStamp in
            if reportLength == 22 {
                let rawPtr = UnsafeRawPointer(report)
                let xRaw = rawPtr.loadUnaligned(fromByteOffset: 6, as: Int32.self)
                let yRaw = rawPtr.loadUnaligned(fromByteOffset: 10, as: Int32.self)
                
                let x = Float(xRaw) / 65536.0
                let y = Float(yRaw) / 65536.0
                
                SlapDetector.shared.processReport(x: x, y: y)
            }
        }
        
        if kr == KERN_SUCCESS {
            var svc = IOIteratorNext(deviceIterator)
            while svc != 0 {
                if let upRef = IORegistryEntryCreateCFProperty(svc, "PrimaryUsagePage" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber,
                   let uRef = IORegistryEntryCreateCFProperty(svc, "PrimaryUsage" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber {
                    
                    if upRef.intValue == PAGE_VENDOR && uRef.intValue == USAGE_ACCEL {
                        if let hidDevice = IOHIDDeviceCreate(kCFAllocatorDefault, svc) {
                            if IOHIDDeviceOpen(hidDevice, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess {
                                let bufferSize = 4096
                                let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
                                reportBuffers.append(buffer)
                                activeDevices.append(hidDevice)
                                
                                IOHIDDeviceRegisterInputReportWithTimeStampCallback(hidDevice, buffer, bufferSize, callback, nil)
                                IOHIDDeviceScheduleWithRunLoop(hidDevice, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
                            }
                        }
                    }
                }
                IOObjectRelease(svc)
                svc = IOIteratorNext(deviceIterator)
            }
            IOObjectRelease(deviceIterator)
        }
    }
}

// MARK: - SwiftUI App
@main
struct OpenSlapApp: App {
    // Make sure the AppDelegate hides the dock icon programmatically if needed,
    // though LSUIElement in Info.plist is the correct way.
    @StateObject private var detector = SlapDetector.shared
    
    var body: some Scene {
        MenuBarExtra("OpenSlap", systemImage: "hand.raised.fill") {
            VStack(spacing: 12) {
                HStack {
                    if let path = Bundle.main.path(forResource: "AppIcon", ofType: "png"),
                       let appIcon = NSImage(contentsOfFile: path) {
                        Image(nsImage: appIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 32, height: 32)
                            .cornerRadius(6)
                            .shadow(radius: 1)
                    } else if let appIcon = NSImage(named: "AppIcon") {
                        Image(nsImage: appIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 32, height: 32)
                            .cornerRadius(6)
                            .shadow(radius: 1)
                    } else {
                        Image(systemName: "hand.raised.fill")
                            .font(.title2)
                            .foregroundColor(.pink)
                    }
                    Text("OpenSlap")
                        .font(.headline)
                        .fontWeight(.bold)
                    Spacer()
                    Text("\(detector.slapCount) slaps")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.2))
                        .cornerRadius(4)
                }
                
                Divider()
                
                VStack(spacing: 8) {
                    Toggle("Enable Slap Detection", isOn: $detector.isEnabled)
                        .toggleStyle(SwitchToggleStyle())
                    
                    Toggle("Sexy Mode (Random Sexy Sounds)", isOn: $detector.isSexyMode)
                        .toggleStyle(SwitchToggleStyle())
                        .tint(.pink)
                    
                    Toggle("Random Custom Sound", isOn: $detector.isRandomCustomMode)
                        .toggleStyle(SwitchToggleStyle())
                        .tint(.blue)
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Volume")
                        Spacer()
                        Text(String(format: "%.0f%%", detector.volume * 100))
                            .monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    Slider(value: $detector.volume, in: 0.0...1.0)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Sensitivity Threshold")
                        Spacer()
                        Text(String(format: "%.3f", detector.threshold))
                            .monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    Slider(value: $detector.threshold, in: 0.001...0.500)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Cooldown (seconds)")
                        Spacer()
                        Text(String(format: "%.2f", detector.cooldown))
                            .monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    Slider(value: $detector.cooldown, in: 0.05...1.0)
                }
                
                HStack {
                    Text("Slap Sound Effect")
                        .font(.body)
                        .fontWeight(.medium)
                    Spacer()
                    Picker("", selection: $detector.selectedSound) {
                        if !detector.customSounds.isEmpty {
                            Section(header: Text("Custom Sounds")) {
                                ForEach(detector.customSounds, id: \.self) { sound in
                                    Text(sound).tag(sound)
                                }
                            }
                        }
                        Section(header: Text("System Sounds")) {
                            ForEach(detector.availableSounds, id: \.self) { sound in
                                Text(sound).tag(sound)
                            }
                        }
                    }
                    .frame(width: 140)
                    .onChange(of: detector.selectedSound) { newSound in
                        // Play a preview of the new sound
                        if detector.customSounds.contains(newSound) {
                            let url = detector.customSoundsURL.appendingPathComponent(newSound)
                            if let sound = NSSound(contentsOf: url, byReference: false) {
                                sound.play()
                            }
                        } else if let sound = NSSound(named: NSSound.Name(newSound)) {
                            sound.play()
                        }
                    }
                }
                .disabled(detector.isSexyMode || detector.isRandomCustomMode)
                .opacity((detector.isSexyMode || detector.isRandomCustomMode) ? 0.5 : 1.0)
                
                Divider()
                
                VStack(spacing: 8) {
                    HStack {
                        Toggle("Play Sound on MagSafe Connect", isOn: $detector.isChargingSoundEnabled)
                            .toggleStyle(SwitchToggleStyle())
                        Spacer()
                    }
                    if detector.isChargingSoundEnabled {
                        HStack {
                            Text("Connect Sound")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Picker("", selection: $detector.chargingSound) {
                                if !detector.customSounds.isEmpty {
                                    Section(header: Text("Custom Sounds")) {
                                        ForEach(detector.customSounds, id: \.self) { sound in
                                            Text(sound).tag(sound)
                                        }
                                    }
                                }
                                Section(header: Text("System Sounds")) {
                                    ForEach(detector.availableSounds, id: \.self) { sound in
                                        Text(sound).tag(sound)
                                    }
                                }
                            }
                            .frame(width: 140)
                            .onChange(of: detector.chargingSound) { newSound in
                                detector.playSound(name: newSound)
                            }
                        }
                    }
                    
                    HStack {
                        Toggle("Play Sound on MagSafe Disconnect", isOn: $detector.isDischargingSoundEnabled)
                            .toggleStyle(SwitchToggleStyle())
                        Spacer()
                    }
                    if detector.isDischargingSoundEnabled {
                        HStack {
                            Text("Disconnect Sound")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Picker("", selection: $detector.dischargingSound) {
                                if !detector.customSounds.isEmpty {
                                    Section(header: Text("Custom Sounds")) {
                                        ForEach(detector.customSounds, id: \.self) { sound in
                                            Text(sound).tag(sound)
                                        }
                                    }
                                }
                                Section(header: Text("System Sounds")) {
                                    ForEach(detector.availableSounds, id: \.self) { sound in
                                        Text(sound).tag(sound)
                                    }
                                }
                            }
                            .frame(width: 140)
                            .onChange(of: detector.dischargingSound) { newSound in
                                detector.playSound(name: newSound)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button("Open Custom Sounds Folder") {
                            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: detector.customSoundsURL.path)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                        
                        Spacer()
                        
                        Button(action: {
                            detector.loadCustomSounds()
                        }) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(.plain)
                        .help("Refresh Sounds")
                    }
                    
                    HStack {
                        Button("Open Sexy Sounds Folder") {
                            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: detector.sexySoundsURL.path)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                        .foregroundColor(.pink)
                        
                        Spacer()
                    }
                }
                .padding(.vertical, 4)
                
                Divider()
                
                Button(action: {
                    NSApplication.shared.terminate(nil)
                }) {
                    Text("Quit OpenSlap")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DefaultButtonStyle())
            }
            .padding()
            .frame(width: 280)
        }
        .menuBarExtraStyle(.window)
    }
}
