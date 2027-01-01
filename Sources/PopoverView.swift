import SwiftUI

struct PopoverView: View {
    @ObservedObject var manager: InputSourceManager
    @ObservedObject var shiftCapsManager: ShiftCapsLockManager
    let onQuit: () -> Void

    @State private var expandedSogouID: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: manager.isLockEnabled ? "lock.fill" : "keyboard")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(manager.isLockEnabled ? Color.accentColor : Color.secondary)
                Text("输入法锁定")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(manager.isLockEnabled ? "已开启" : "已关闭")
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(manager.isLockEnabled ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.14))
                    )
                    .foregroundStyle(manager.isLockEnabled ? Color.accentColor : Color.secondary)
            }

            Divider()

            // Lock Toggle
            Toggle(isOn: $manager.isLockEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("开启默认输入法固定")
                        .font(.system(size: 13, weight: .medium))
                    Text("系统自动切换时自动切回所选输入法")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)

            // Default Input Source Selector
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("默认输入法")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        manager.refreshSources()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.borderless)
                    .help("刷新输入法列表")
                }

                if manager.availableSources.isEmpty {
                    Text("未检测到可用输入法")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 2) {
                        ForEach(manager.availableSources) { source in
                            let isSelected = (source.id == manager.defaultSourceID)
                            let isSogou = InputSourceManager.isSogouSource(source.id)
                            let isExpanded = (expandedSogouID == source.id)

                            VStack(spacing: 0) {
                                HStack(spacing: 6) {
                                    Button {
                                        manager.selectDefaultSource(source.id)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 13))
                                                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.6))
                                            Text(source.name)
                                                .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Spacer(minLength: 4)
                                            if source.id == manager.currentSourceID {
                                                Text("当前")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.12)))
                                            }
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if isSogou {
                                        Button {
                                            withAnimation(.easeInOut(duration: 0.16)) {
                                                if isExpanded {
                                                    expandedSogouID = nil
                                                } else {
                                                    shiftCapsManager.refreshAccessibilityStatus()
                                                    expandedSogouID = source.id
                                                }
                                            }
                                        } label: {
                                            Image(systemName: isExpanded ? "gearshape.fill" : "gearshape")
                                                .font(.system(size: 12))
                                                .foregroundStyle(
                                                    (isExpanded || shiftCapsManager.isEnabled)
                                                        ? Color.accentColor
                                                        : Color.secondary
                                                )
                                                .frame(width: 20, height: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.borderless)
                                        .help("搜狗输入法增强设置")
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
                                )

                                if isSogou && isExpanded {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Toggle(isOn: $shiftCapsManager.isEnabled) {
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text("轻按 Shift 切换大小写")
                                                    .font(.system(size: 11.5, weight: .medium))
                                                Text("软件大写（不触发 Caps Lock）；Shift+字母反向")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .toggleStyle(.switch)
                                        .controlSize(.mini)

                                        if shiftCapsManager.isEnabled {
                                            if !shiftCapsManager.isAccessibilityGranted {
                                                HStack(spacing: 6) {
                                                    Image(systemName: "exclamationmark.triangle.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.orange)
                                                    Text("需要「辅助功能」权限")
                                                        .font(.system(size: 10.5))
                                                        .foregroundStyle(.secondary)
                                                    Spacer()
                                                    Button("去授权") {
                                                        shiftCapsManager.requestAccessibilityPermission()
                                                    }
                                                    .controlSize(.mini)
                                                }
                                            } else if shiftCapsManager.isTapRunning {
                                                HStack(spacing: 4) {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.green)
                                                    Text(
                                                        shiftCapsManager.isSoftwareCapsLockOn
                                                            ? "已生效 · 当前大写已开启（轻按 Shift 关闭）"
                                                            : "已生效（仅在搜狗输入法下触发）"
                                                    )
                                                        .font(.system(size: 10.5))
                                                        .foregroundStyle(.secondary)
                                                }
                                            } else {
                                                HStack(spacing: 6) {
                                                    Image(systemName: "exclamationmark.circle.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.orange)
                                                    Text("监听未启动，请重试授权")
                                                        .font(.system(size: 10.5))
                                                        .foregroundStyle(.secondary)
                                                    Spacer()
                                                    Button("重试") {
                                                        shiftCapsManager.refreshAccessibilityStatus()
                                                    }
                                                    .controlSize(.mini)
                                                }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(Color.primary.opacity(0.04))
                                    )
                                    .padding(.horizontal, 4)
                                    .padding(.top, 3)
                                    .padding(.bottom, 4)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                                }
                            }
                        }
                    }
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
            }

            // Actions Row
            HStack(spacing: 8) {
                Button {
                    manager.enforceDefaultNow()
                } label: {
                    Label("立即切换", systemImage: "arrow.uturn.backward")
                        .font(.system(size: 11.5))
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.small)
                .disabled(manager.defaultSourceID.isEmpty)
            }

            Divider()

            // Footer: Launch at login & Quit
            HStack {
                if #available(macOS 13.0, *) {
                    Toggle("开机自启", isOn: Binding(
                        get: { manager.launchAtLogin },
                        set: { manager.setLaunchAtLogin($0) }
                    ))
                    .font(.system(size: 11.5))
                    .toggleStyle(.checkbox)
                }
                Spacer()
                Button("退出") {
                    onQuit()
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 300)
    }
}
