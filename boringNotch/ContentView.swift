//
//  ContentView.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan Goswami  on 02/08/24
//  Modified by Richard Kunkli on 24/08/2024.
//

import AVFoundation
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI
import SwiftUIIntrospect

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var webcamManager = WebcamManager.shared

    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var brightnessManager = BrightnessManager.shared
    @ObservedObject var volumeManager = VolumeManager.shared
    private let clock = NotchClock.shared
    private let weather = WeatherManager.shared
    private let notices = NoticeCenter.shared
    private let snap = SnapCenter.shared
    @ObservedObject private var shelf = ShelfStateViewModel.shared
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering: Bool = false
    @State private var anyDropDebounceTask: Task<Void, Never>?

    @State private var gestureProgress: CGFloat = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var haptics: Bool = false

    @Default(.showNotHumanFace) var showNotHumanFace
    @Default(.panelSize) private var panelSize
    @Default(.tabBarStyle) private var tabBarStyle
    @Default(.closedLeftSlot) private var closedLeftSlot
    @Default(.closedNotchAdapts) private var closedNotchAdapts
    @Default(.closedRightSlot) private var closedRightSlot

    /// En verre, une annonce se détache sous l'encoche fermée ; sinon l'encoche s'agrandit, en noir.
    private var glass = OpenNotchGlass()

    private let animationSpring = NotchTheme.openAnimation

    private var closedLayout: ClosedNotchLayout {
        ClosedNotchLayout(
            left: closedLeftSlot, right: closedRightSlot,
            isMusicVisible: (musicManager.isPlaying || !musicManager.isPlayerIdle)
                && coordinator.musicLiveActivityEnabled,
            isTimerVisible: clock.isTiming, isWeatherVisible: weather.report != nil,
            shelfCount: Defaults[.boringShelf] ? shelf.items.count : 0,
            rainMinutes: weather.rainMinutes, isAutomatic: closedNotchAdapts,
            openTasks: Defaults[.showNotes] ? NotesStore.shared.remaining : 0,
            height: vm.effectiveClosedNotchHeight)
    }

    private var closedNotice: NotchNotice? { vm.notchState == .closed ? notices.current : nil }
    private var isLevelShown: Bool { coordinator.sneakPeek.show && coordinator.sneakPeek.type.isLevel }

    private var topCornerRadius: CGFloat {
       ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.top
                : cornerRadiusInsets.closed.top
    }

    private var currentNotchShape: NotchShape {
        NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.bottom
                : cornerRadiusInsets.closed.bottom
        )
    }

    private var computedChinWidth: CGFloat {
        var chinWidth: CGFloat = vm.closedNotchSize.width

        if vm.notchState == .closed && !vm.hideOnClosed {
            if !closedLayout.isEmpty {
                chinWidth += 2 * (closedLayout.sideWidth + ClosedNotchLayout.spacing + 2)
            } else if showNotHumanFace {
                chinWidth += (2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20)
            }
        }

        return chinWidth
    }

    var body: some View {
        // Calculate scale based on gesture progress only
        let gestureScale: CGFloat = {
            guard gestureProgress != 0 else { return 1.0 }
            let scaleFactor = 1.0 + gestureProgress * 0.01
            return max(0.6, scaleFactor)
        }()
        
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                let mainLayout = NotchLayout()
                    .frame(alignment: .top)
                    .padding(
                        .horizontal,
                        vm.notchState == .open
                        ? cornerRadiusInsets.opened.top
                        : cornerRadiusInsets.closed.bottom
                    )
                    .frame(width: vm.notchState == .open ? vm.notchSize.width : nil)
                    .background {
                        OpenNotchBackground(
                            shape: currentNotchShape,
                            isOpen: vm.notchState == .open && !vm.isShowingWelcome && !snap.isShowing(vm))
                    }
                    .clipShape(currentNotchShape)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(.black)
                            .frame(height: 1)
                            .padding(.horizontal, topCornerRadius)
                    }
                    .shadow(
                        color: ((vm.notchState == .open || isHovering) && Defaults[.enableShadow])
                            ? .black.opacity(0.7) : .clear, radius: Defaults[.cornerRadiusScaling] ? 6 : 4
                    )
                    .padding(
                        .bottom,
                        vm.effectiveClosedNotchHeight == 0 ? 10 : 0
                    )
                
                VStack(spacing: 0) {
                mainLayout
                    .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: vm.notchState)
                    .animation(.smooth, value: gestureProgress)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        doOpen(on: noticeModule)
                    }
                    .conditionalModifier(Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .down) { translation, phase in
                                handleDownGesture(translation: translation, phase: phase)
                            }
                    }
                    .conditionalModifier(Defaults[.closeGestureEnabled] && Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .up) { translation, phase in
                                handleUpGesture(translation: translation, phase: phase)
                            }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
                        if vm.notchState == .open && !isHovering && !vm.isHeldOpen {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if self.vm.notchState == .open && !self.isHovering && !self.vm.isHeldOpen && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .onChange(of: vm.notchState) { _, newState in
                        if newState == .closed && isHovering {
                            withAnimation {
                                isHovering = false
                            }
                        }
                    }
                    .onChange(of: vm.isHeldOpen) {
                        if !vm.isHeldOpen && !isHovering && vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if !self.vm.isHeldOpen && !self.isHovering && self.vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Settings") {
                            DispatchQueue.main.async {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                        //                    Button("Edit") { // Doesnt work....
                        //                        let dn = DynamicNotch(content: EditPanelView())
                        //                        dn.toggle()
                        //                    }
                        //                    .keyboardShortcut("E", modifiers: .command)
                    }
                if vm.notchState == .closed, glass.isOn {
                    NoticeDropArea(level: isLevelShown ? coordinator.sneakPeek : nil, notice: closedNotice) {
                        doOpen(on: noticeModule)
                    }
                    // Sort de derrière l'encoche.
                    .zIndex(-1)
                }
                if vm.notchState == .open && !vm.isShowingWelcome && !snap.isShowing(vm) {
                    UnderNotchBar(vm: vm)
                        .transition(.opacity.combined(with: .offset(y: -14)))
                }
                }
                // L'encoche et la barre ne font qu'un pour la souris : passer de l'une à l'autre
                // ne ferme rien.
                .onHover(perform: handleHover)
                if vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: computedChinWidth, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: windowSize.width, maxHeight: windowSize.height, alignment: .top)
        .scaleEffect(
            x: gestureScale,
            y: gestureScale,
            anchor: .top
        )
        .animation(.smooth, value: gestureProgress)
        .background(dragDetector)
        .preferredColorScheme(.dark)
        .environmentObject(vm)
        .onChange(of: panelSize) { withAnimation(animationSpring) { vm.refreshOpenSize() } }
        .onChange(of: tabBarStyle) { withAnimation(animationSpring) { vm.refreshOpenSize() } }
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            anyDropDebounceTask?.cancel()

            if isTargeted {
                if vm.notchState == .closed {
                    doOpen(on: .shelf)
                }
                return
            }

            anyDropDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }

                if vm.dropEvent {
                    vm.dropEvent = false
                    return
                }

                vm.dropEvent = false
                if !SharingStateManager.shared.preventNotchClose {
                    vm.close()
                }
            }
        }
    }

    @ViewBuilder
    func NotchLayout() -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading) {
                    if isLevelShown, vm.notchState == .closed, !glass.isOn {
                        ClosedLevelView(
                            type: coordinator.sneakPeek.type, value: coordinator.sneakPeek.value,
                            notchWidth: vm.closedNotchSize.width, height: vm.closedNotchSize.height)
                            .transition(.opacity)
                    } else if let notice = closedNotice, !glass.isOn {
                        ClosedNoticeView(
                            notice: notice, notchWidth: vm.closedNotchSize.width,
                            height: vm.closedNotchSize.height)
                            .id(notice.subject)
                            .transition(.opacity)
                      } else if vm.notchState == .open {
                          EmptyView()
                      } else if !closedLayout.isEmpty && !vm.hideOnClosed {
                          ClosedNotchView(layout: closedLayout, notchWidth: vm.closedNotchSize.width)
                              .transition(.opacity)
                      } else if showNotHumanFace && !vm.hideOnClosed {
                          BoringFaceAnimation()
                       } else {
                           Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
                       }
              }
              .zIndex(2)
            if vm.notchState == .open {
                // Taille fixe dès le début : le contenu ne se réorganise pas pendant l'ouverture.
                Group {
                    if vm.isShowingWelcome {
                        NotchWelcomeView(headerHeight: NotchMetrics.headerHeight(closedHeight: vm.closedNotchSize.height))
                    } else if snap.isShowing(vm) {
                        SnapPane()
                    } else {
                        OpenNotchView()
                    }
                }
                    .frame(
                        width: vm.notchSize.width - 2 * cornerRadiusInsets.opened.top,
                        height: vm.notchSize.height, alignment: .top)
                    .transition(.opacity.animation(.easeOut(duration: 0.24)))
                .zIndex(1)
                .allowsHitTesting(vm.notchState == .open)
                .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
            }
        }
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], delegate: GeneralDropTargetDelegate(isTargeted: $vm.generalDropTargeting))
    }

    @ViewBuilder
    func BoringFaceAnimation() -> some View {
        HStack {
            HStack {
                Rectangle()
                    .fill(.clear)
                    .frame(
                        width: max(0, vm.effectiveClosedNotchHeight - 12),
                        height: max(0, vm.effectiveClosedNotchHeight - 12)
                    )
                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 20)
                MinimalFaceFeatures()
            }
        }.frame(
            height: vm.effectiveClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    var dragDetector: some View {
        if Defaults[.boringShelf] && vm.notchState == .closed {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
            vm.dropEvent = true
            ShelfStateViewModel.shared.load(providers)
            return true
        }
        } else {
            EmptyView()
        }
    }

    /// Un clic sur une annonce ouvre l'onglet dont elle parle.
    private var noticeModule: NotchViews? {
        switch closedNotice?.content {
        case .track: return .music
        case .event: return .calendar
        case .timerEnd: return .timer
        case .line, .update, nil: return nil
        }
    }

    private func doOpen(on module: NotchViews? = nil) {
        // Un clic dans l'encoche déjà ouverte ne doit pas changer d'onglet.
        guard vm.notchState == .closed else { return }
        withAnimation(reduceMotion ? nil : animationSpring) {
            vm.open(on: module)
        }
    }

    // MARK: - Hover Management

    private func handleHover(_ hovering: Bool) {
        if vm.isShowingWelcome { return }
        hoverTask?.cancel()
        // Ouverte, seule l'annonce elle-même se retient : elle prend la place des onglets.
        if vm.notchState == .closed { notices.isHeld = hovering && notices.current?.hasButtons == true }

        if hovering {
            withAnimation(animationSpring) {
                isHovering = true
            }
            
            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }
            
            guard vm.notchState == .closed,
                  !coordinator.sneakPeek.show, closedNotice?.hasButtons != true,
                  Defaults[.openNotchOnHover] else { return }
            
            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering,
                          !self.coordinator.sneakPeek.show, self.closedNotice?.hasButtons != true
                    else { return }
                    
                    self.doOpen()
                }
            }
        } else {
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    withAnimation(animationSpring) {
                        self.isHovering = false
                    }
                    
                    if self.vm.notchState == .open && !self.vm.isHeldOpen && !SharingStateManager.shared.preventNotchClose {
                        self.vm.close()
                    }
                }
            }
        }
    }

    // MARK: - Gesture Handling

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed else { return }

        if phase == .ended {
            withAnimation(animationSpring) { gestureProgress = .zero }
            return
        }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * 20
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
            doOpen()
        }
    }

    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open && !vm.isHoveringCalendar && !vm.isShowingWelcome else { return }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * -20
        }

        if phase == .ended {
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            withAnimation(animationSpring) {
                isHovering = false
            }
            if !SharingStateManager.shared.preventNotchClose { 
                gestureProgress = .zero
                vm.close()
            }

            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }
}

struct FullScreenDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let onDrop: () -> Void

    func dropEntered(info _: DropInfo) {
        isTargeted = true
    }

    func dropExited(info _: DropInfo) {
        isTargeted = false
    }

    func performDrop(info _: DropInfo) -> Bool {
        isTargeted = false
        onDrop()
        return true
    }

}

struct GeneralDropTargetDelegate: DropDelegate {
    @Binding var isTargeted: Bool

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .cancel)
    }

    func performDrop(info: DropInfo) -> Bool {
        return false
    }
}

#Preview {
    let vm = BoringViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}
