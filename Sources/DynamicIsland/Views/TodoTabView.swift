import AppKit
import SwiftUI

/// AuraIsland persistent To-Do hub (待办清单) with clean materiality and theme-adapted surfaces.
public struct TodoTabView: View {
    @ObservedObject public var store: IslandStateStore

    @StateObject private var uiState = TodoTabUIState()

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { store.currentTheme }
    private var todo: TodoStore { store.todo }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    private var displayedItems: [TodoItem] {
        uiState.showPendingOnly ? todo.pendingItems : todo.sortedItems
    }

    public var body: some View {
        HStack(spacing: isNotched ? 12 : IslandSpacing.md) {
            progressSummaryRail
            taskListColumn
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear {
            if store.isEditingTodo {
                store.setEditingTodo(false)
            }
        }
    }

    // MARK: - Left Progress & Filter Rail

    private var progressSummaryRail: some View {
        let ratio = todo.totalCount > 0 ? todo.completionRatio : 0.0
        let allDone = todo.totalCount > 0 && todo.pendingCount == 0
        let ringSize: CGFloat = store.isThemePickerOpen ? 56 : (isNotched ? 72 : 60)

        return VStack(spacing: store.isThemePickerOpen ? 6 : 10) {
            Spacer(minLength: 0)

            ZStack {
                if theme.usesPrecisionDialDetails {
                    PrecisionDialTicks(ringDiameter: ringSize, color: theme.textSecondary)
                }

                Circle()
                    .stroke(theme.controlTrackFill, lineWidth: 5.5)
                    .frame(width: ringSize, height: ringSize)

                if ratio > 0 {
                    Circle()
                        .trim(from: 0, to: ratio)
                        .stroke(
                            AngularGradient(
                                colors: allDone
                                    ? [IslandColors.statusSuccess, Color(hex: 0x86EFAC), IslandColors.statusSuccess]
                                    : [theme.deepAccent, theme.primaryAccent, theme.secondaryAccent, theme.tertiaryAccent, theme.deepAccent],
                                center: .center,
                                startAngle: .degrees(-90),
                                endAngle: .degrees(270)
                            ),
                            style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: ringSize, height: ringSize)
                        .shadow(color: (allDone ? IslandColors.statusSuccess : theme.primaryAccent).opacity(0.32 * theme.haloOpacityScale), radius: 5, x: 0, y: 0)
                        .animation(IslandPhysics.tabSwitchSpring, value: ratio)
                }

                VStack(spacing: 1) {
                    if todo.totalCount == 0 {
                        Image(systemName: "checklist")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(theme.secondaryAccent)
                    } else if allDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(IslandColors.statusSuccess)
                        Text("已完成")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(IslandColors.statusSuccess.opacity(0.90))
                    } else {
                        Text("\(todo.completedCount)/\(todo.totalCount)")
                            .font(.system(size: store.isThemePickerOpen ? 13 : 15, weight: .bold, design: theme.usesTechnicalTypography ? .monospaced : .rounded))
                            .foregroundStyle(theme.textPrimary)
                            .islandTabularNumbers()
                        Text("待办 \(todo.pendingCount)")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(theme.primaryAccent)
                            .islandTabularNumbers()
                    }
                }
            }
            .frame(height: ringSize + 4)

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                filterChip(title: "全部", isActive: !uiState.showPendingOnly) {
                    withAnimation(IslandPhysics.microSpring) { uiState.showPendingOnly = false }
                }
                filterChip(title: "未完成", isActive: uiState.showPendingOnly) {
                    withAnimation(IslandPhysics.microSpring) { uiState.showPendingOnly = true }
                }
            }

            if todo.completedCount > 0 && !store.isThemePickerOpen {
                Button {
                    withAnimation(IslandPhysics.microSpring) {
                        todo.clearCompleted()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "trash")
                            .font(.system(size: 9, weight: .semibold))
                        Text("清理已完成")
                            .font(.system(size: 9.5, weight: .medium))
                    }
                    .foregroundStyle(theme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 22)
                }
                .buttonStyle(IslandPressButtonStyle())
            } else if !store.isThemePickerOpen {
                Text(todo.highPriorityPendingCount > 0 ? "含 \(todo.highPriorityPendingCount) 项重要待办" : "随时记录灵感")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(todo.highPriorityPendingCount > 0 ? theme.secondaryAccent : theme.textTertiary)
                    .lineLimit(1)
                    .frame(height: 22)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(width: isNotched ? 152 : 132)
        .frame(maxHeight: .infinity)
        .islandCardSurface(theme: theme, cornerRadius: 16, isHighlighted: false)
    }

    private func filterChip(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? theme.textPrimary : theme.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 22)
                .islandPillSurface(theme: theme, isActive: isActive)
        }
        .buttonStyle(IslandPressButtonStyle())
    }

    // MARK: - Right Quick-Add + Task List Column

    private var taskListColumn: some View {
        let maxVisible = store.isThemePickerOpen ? 2 : 3
        let rowHeight: CGFloat = store.isThemePickerOpen ? (isNotched ? 42 : 34) : (isNotched ? 48 : 35)

        return VStack(spacing: 7) {
            quickAddBar

            if displayedItems.isEmpty {
                emptyTodoPlaceholder
            } else if store.isSnapshotMode || displayedItems.count <= maxVisible {
                VStack(spacing: 3) {
                    ForEach(displayedItems.prefix(maxVisible)) { item in
                        todoRow(item: item, height: rowHeight)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 3) {
                        ForEach(displayedItems) { item in
                            todoRow(item: item, height: rowHeight)
                        }
                    }
                    .padding(.bottom, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var quickAddBar: some View {
        TodoQuickAddBar(
            theme: theme,
            isEditing: store.isEditingTodo && !store.isSnapshotMode,
            isSnapshotMode: store.isSnapshotMode,
            onSetEditing: { store.setEditingTodo($0) },
            onSubmit: { title, priority in
                withAnimation(IslandPhysics.tabSwitchSpring) {
                    _ = todo.addItem(title: title, priority: priority)
                }
            }
        )
    }

    private func todoRow(item: TodoItem, height: CGFloat) -> some View {
        TodoRowView(
            item: item,
            theme: theme,
            rowHeight: height,
            onToggleComplete: {
                withAnimation(IslandPhysics.tabSwitchSpring) {
                    todo.toggleCompleted(id: item.id)
                }
            },
            onTogglePriority: {
                withAnimation(IslandPhysics.microSpring) {
                    todo.togglePriority(id: item.id)
                }
            },
            onRemove: {
                withAnimation(IslandPhysics.microSpring) {
                    todo.removeItem(id: item.id)
                }
            }
        )
    }

    private var emptyTodoPlaceholder: some View {
        let finished = uiState.showPendingOnly && todo.totalCount > 0
        return Button {
            guard !store.isSnapshotMode else { return }
            store.setEditingTodo(true)
        } label: {
            HStack(spacing: 4) {
                EmptyStateIllustration(subject: finished ? .complete : .tasks,
                                       theme: theme, highlighted: uiState.emptyHovered)
                VStack(alignment: .leading, spacing: 5) {
                    Text(finished ? "全部完成" : "还没有待办")
                        .font(IslandTypography.sectionTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text("点击这里，记下一件事")
                        .font(IslandTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(.trailing, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.015))
        .onHover { uiState.emptyHovered = $0 }
        .help("添加待办")
    }
}

/// Isolated quick-add input bar so typing never re-renders the progress ring or task list.
private struct TodoQuickAddBar: View {
    let theme: IslandTheme
    let isEditing: Bool
    let isSnapshotMode: Bool
    let onSetEditing: (Bool) -> Void
    let onSubmit: (String, TodoPriority) -> Void

    @StateObject private var draftState = TodoDraftState()
    @FocusState private var isInputFocused: Bool

    var body: some View {
        let canSubmit = !draftState.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let barShape = SquircleCardShape(cornerRadius: 11 * theme.cardRadiusScale)

        HStack(spacing: 7) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(isEditing || canSubmit ? theme.primaryAccent : theme.textSecondary)

            if isEditing {
                TextField("添加待办，按回车保存", text: $draftState.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .focused($isInputFocused)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                            isInputFocused = true
                        }
                    }
                    .onSubmit {
                        submitDraft()
                    }
                    .onExitCommand {
                        isInputFocused = false
                        onSetEditing(false)
                    }
            } else {
                Text(draftState.title.isEmpty ? "添加待办，按回车保存" : draftState.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(draftState.title.isEmpty ? theme.textTertiary : theme.textPrimary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !isSnapshotMode else { return }
                        onSetEditing(true)
                    }
            }

            Button {
                withAnimation(IslandPhysics.microSpring) {
                    draftState.isHighPriority.toggle()
                }
            } label: {
                Image(systemName: draftState.isHighPriority ? "flag.fill" : "flag")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(draftState.isHighPriority ? theme.primaryAccent : theme.textTertiary)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle()
                            .fill(draftState.isHighPriority ? theme.surfaceTint : Color.clear)
                    )
            }
            .buttonStyle(IslandPressButtonStyle())
            .help(draftState.isHighPriority ? "已标为重要待办" : "标为重要待办")

            Button {
                submitDraft()
            } label: {
                Text("添加")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(canSubmit ? theme.primaryButtonForeground : theme.textTertiary)
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(
                        CapsulePillShape()
                            .fill(
                                canSubmit
                                    ? AnyShapeStyle(theme.primaryButtonGradient)
                                    : AnyShapeStyle(theme.cardFill)
                            )
                    )
            }
            .buttonStyle(IslandPressButtonStyle())
            .disabled(!canSubmit)
        }
        .padding(.horizontal, 10)
        .frame(height: 33)
        .background(
            barShape.fill(isEditing ? theme.surfaceTint : theme.cardFill)
        )
        .overlay(
            barShape.strokeBorder(
                isEditing ? theme.pillBorder : theme.hairlineSubtle,
                lineWidth: isEditing ? 0.9 : 0.65
            )
        )
        .contentShape(barShape)
        .onTapGesture {
            guard !isSnapshotMode, !isEditing else { return }
            onSetEditing(true)
        }
        .onChange(of: isInputFocused) { _, focused in
            onSetEditing(focused)
        }
        .onChange(of: isEditing) { _, editing in
            if !editing && isInputFocused {
                isInputFocused = false
            }
        }
        .onDisappear {
            if isInputFocused {
                isInputFocused = false
            }
        }
    }

    private func submitDraft() {
        let trimmed = draftState.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isInputFocused = false
            onSetEditing(false)
            return
        }
        let priority: TodoPriority = draftState.isHighPriority ? .high : .normal
        onSubmit(trimmed, priority)
        draftState.title = ""
        draftState.isHighPriority = false
        isInputFocused = false
        onSetEditing(false)
    }
}

@MainActor
private final class TodoDraftState: ObservableObject {
    @Published var title: String = ""
    @Published var isHighPriority: Bool = false
}

@MainActor
private final class TodoTabUIState: ObservableObject {
    @Published var showPendingOnly: Bool = false
    @Published var emptyHovered = false
}

@MainActor
private final class TodoRowHoverState: ObservableObject {
    @Published var isHovered: Bool = false
    @Published var isDeleteHovered: Bool = false
}

private struct TodoRowView: View {
    let item: TodoItem
    let theme: IslandTheme
    let rowHeight: CGFloat
    let onToggleComplete: () -> Void
    let onTogglePriority: () -> Void
    let onRemove: () -> Void

    @StateObject private var hoverState = TodoRowHoverState()

    var body: some View {
        HStack(spacing: 9.5) {
            Button(action: onToggleComplete) {
                ZStack {
                    Circle()
                        .fill(
                            item.isCompleted
                                ? AnyShapeStyle(theme.primaryButtonGradient)
                                : AnyShapeStyle(item.priority == .high ? theme.primaryAccent.opacity(0.14) : Color.clear)
                        )
                        .frame(width: 17.5, height: 17.5)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    item.isCompleted
                                        ? Color.clear
                                        : (item.priority == .high ? theme.primaryAccent.opacity(0.85) : theme.hairlineBright),
                                    lineWidth: 1.25
                                )
                        )

                    if item.isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(theme.primaryButtonForeground)
                    }
                }
                .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.08))

            Text(item.title)
                .font(.system(size: 12.5, weight: item.isCompleted ? .regular : .medium))
                .foregroundStyle(item.isCompleted ? theme.textTertiary : theme.textPrimary)
                .strikethrough(item.isCompleted, color: theme.textTertiary.opacity(0.8))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 3) {
                if item.priority == .high && !item.isCompleted {
                    Button(action: onTogglePriority) {
                        HStack(spacing: 3) {
                            Image(systemName: "flag.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text("重要")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(theme.primaryAccent)
                        .padding(.horizontal, 6.5)
                        .frame(height: 19)
                        .background(
                            CapsulePillShape()
                                .fill(theme.surfaceTint)
                        )
                    }
                    .buttonStyle(IslandPressButtonStyle())
                    .help("取消重要标记")
                } else if !item.isCompleted {
                    Button(action: onTogglePriority) {
                        Image(systemName: "flag")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                            .islandFileActionButtonSurface(theme: theme, isHovered: false, isDestructive: false)
                    }
                    .buttonStyle(IslandPressButtonStyle())
                    .opacity(hoverState.isHovered ? 1 : 0)
                    .allowsHitTesting(hoverState.isHovered)
                    .help("标为重要")
                }

                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(
                            hoverState.isDeleteHovered
                                ? IslandColors.statusCritical
                                : (hoverState.isHovered ? theme.textSecondary : theme.textTertiary.opacity(0.50))
                        )
                        .islandFileActionButtonSurface(
                            theme: theme,
                            isHovered: hoverState.isDeleteHovered,
                            isDestructive: true
                        )
                }
                .buttonStyle(IslandPressButtonStyle())
                .onHover { hoverState.isDeleteHovered = $0 }
                .help("删除待办")
            }
        }
        .padding(.horizontal, 11)
        .frame(height: rowHeight)
        .islandListRowSurface(theme: theme, isHovered: hoverState.isHovered)
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isHovered = hovering
            }
        }
    }
}
