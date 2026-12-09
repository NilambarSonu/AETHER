// Modified for AETHER (November 2026). Copyright (C) 2026 Nilambar Behera.
// Licensed under the GNU General Public License, Version 3.0 (GPLv3).

import AetherEngine
import CodeCatchCore
import DroppyKit
import SwiftUI

/// Presents transient notch strips and cards through Droppy's fair `host.hud` queue,
/// displaying real service brand icons and sender identity inside the notch.
@MainActor
final class AetherHUDBridge {
    private var host: DropletHost?
    private weak var model: AetherAppModel?

    func start(host: DropletHost, model: AetherAppModel) {
        self.host = host
        self.model = model
    }

    func stop() {
        host = nil
        model = nil
    }

    func presentArrivalHUD(for item: CodeItem, userInitiated: Bool) {
        guard let host, let model else { return }

        if userInitiated && !item.isLink && model.isUnlocked && model.clipboard.holds(item) {
            presentCopiedHUD(service: item.service)
            return
        }

        let itemID = item.id
        let hudID = "aether-arrival-\(itemID.uuidString)"

        host.hud.present(
            DropletHUDRequest(
                id: hudID,
                duration: 5.5,
                priority: .normal,
                accessibilityLabel: "\(item.service) \(item.isLink ? "sign-in link" : "verification code")",
                isExpanded: true,
                expandedContentHeight: 88
            ) {
                AetherHUDStripView(
                    item: item,
                    model: model,
                    icons: model.icons
                )
            } expanded: {
                AetherHUDCardView(
                    item: item,
                    model: model,
                    icons: model.icons,
                    onCopyOrOpen: { [weak model, weak self] in
                        model?.unlocked { [weak model, weak self] in
                            guard let model else { return }
                            if item.isLink {
                                model.open(item)
                            } else {
                                model.copy(item, userInitiated: false)
                                self?.presentCopiedHUD(service: item.service)
                            }
                            self?.host?.hud.dismiss(id: hudID)
                        }
                    },
                    onOpenShelf: { [weak self] in
                        self?.host?.hud.dismiss(id: hudID)
                        _ = self?.host?.shelf.open(revealing: AetherDroplet.widgetID)
                    }
                )
            }
        )
    }

    func presentCopiedHUD(service: String) {
        guard let host else { return }
        host.hud.present(DropletHUDRequest(
            id: "aether-copied",
            duration: 2.0,
            priority: .normal,
            accessibilityLabel: "Copied \(service) code",
            card: DropletHUDCard(
                title: "Copied to clipboard",
                message: service,
                systemImage: "checkmark.circle.fill",
                tint: .green
            ),
            isExpanded: false
        ) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: DroppyLiveActivityMetrics.iconSize, weight: .semibold))
                .foregroundStyle(.green)
        } trailing: {
            Text(verbatim: "Copied")
                .font(.system(size: DroppyLiveActivityMetrics.labelFontSize, weight: .semibold))
                .foregroundStyle(AdaptiveColors.notchSurfacePrimaryText)
        })
    }
}

private struct AetherHUDStripView: View {
    let item: CodeItem
    @ObservedObject var model: AetherAppModel
    @ObservedObject var icons: AetherIconStore

    var body: some View {
        let unlocked = model.isUnlocked
        let blur = model.isOn(AetherPrefs.blurCodes)
        let trailingText = item.isLink
            ? (item.destination?.host ?? "Link")
            : (!unlocked ? "Locked" : blur ? "••••••" : AetherNotificationBridge.formatCode(item.code))

        HStack(spacing: DroppyLiveActivityMetrics.contentSpacing) {
            HStack(spacing: 6) {
                AetherServiceAvatar(
                    item: item,
                    icons: icons,
                    model: model,
                    size: 18,
                    showsOriginBadge: false
                )
                Text(verbatim: item.service)
                    .font(.system(size: DroppyLiveActivityMetrics.labelFontSize, weight: .semibold))
                    .foregroundStyle(AdaptiveColors.notchSurfacePrimaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Text(verbatim: trailingText)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(unlocked ? AdaptiveColors.notchSurfacePrimaryText : AdaptiveColors.notchSurfaceSecondaryText)
                .lineLimit(1)
        }
    }
}

private struct AetherHUDCardView: View {
    let item: CodeItem
    @ObservedObject var model: AetherAppModel
    @ObservedObject var icons: AetherIconStore
    let onCopyOrOpen: () -> Void
    let onOpenShelf: () -> Void

    var body: some View {
        let unlocked = model.isUnlocked
        let blur = model.isOn(AetherPrefs.blurCodes)
        let showPreviews = model.isOn(AetherPrefs.showPreviews)

        VStack(alignment: .leading, spacing: DroppySpacing.smd) {
            HStack(alignment: .center, spacing: DroppySpacing.sm) {
                AetherServiceAvatar(
                    item: item,
                    icons: icons,
                    model: model,
                    size: 34,
                    showsOriginBadge: true
                )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(verbatim: item.service)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AdaptiveColors.notchSurfacePrimaryText)
                            .lineLimit(1)
                        AetherVerificationBadge(item: item, size: 11)
                    }

                    if let secondary = secondarySubtitle(unlocked: unlocked, showPreviews: showPreviews) {
                        Text(verbatim: secondary)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(item.hasFailedSenderAuth ? AnyShapeStyle(.orange) : AnyShapeStyle(AdaptiveColors.notchSurfaceSecondaryText))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .layoutPriority(0)

                if item.isLink {
                    Image(systemName: item.resetsPassword ? "lock.rotation" : "link.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(item.resetsPassword ? .orange : .teal)
                        .layoutPriority(2)
                } else if unlocked {
                    HStack(spacing: 5) {
                        AetherCodeDigitsText(
                            code: item.code,
                            locked: false,
                            concealed: blur,
                            fontSize: 18,
                            weight: .bold
                        )
                        .foregroundStyle(AdaptiveColors.notchSurfacePrimaryText)
                        if item.expires > model.now {
                            AetherExpiryRing(item: item, now: model.now, size: 13)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                } else {
                    Label("Locked", systemImage: "lock.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(2)
                }
            }

            HStack(spacing: DroppySpacing.sm) {
                Button(action: onCopyOrOpen) {
                    Text(primaryButtonTitle(unlocked: unlocked))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DroppyAccentButtonStyle(color: item.isLink ? .teal : .blue, size: .small))

                Button(action: onOpenShelf) {
                    Text("View")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DroppyQuietButtonStyle(size: .small))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func secondarySubtitle(unlocked: Bool, showPreviews: Bool) -> String? {
        AetherSubtitleFormatter.cleanSubtitle(for: item, unlocked: unlocked, showPreviews: showPreviews)
    }

    private func primaryButtonTitle(unlocked: Bool) -> String {
        if item.isLink {
            return unlocked ? "Open Link" : "Unlock & Open"
        }
        return unlocked ? "Copy Code" : "Unlock & Copy"
    }
}
