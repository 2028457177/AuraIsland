import AppKit
import SwiftUI

/// AuraIsland 1.0 persistent To-Do hub (待办清单) in flagship Midnight Rose:
/// - Left summary rail: luminous completion progress ring, pending/completed summary, filter & clean-up pill
/// - Right task column: instant inline quick-add bar (activates panel key focus ONLY while typing) +
///   priority-sorted interactive checklist with rose checkmark springs, importance flags, and persistence.
public struct TodoTabView: View {
    @ObservedObject public var store: IslandStateStore

    @StateObject private var uiState = TodoTabUIState()
    @FocusState private var isInputFocused: Bool

    public init(store: IslandStateStore) {
        self.store = store
    }

    private var theme: IslandTheme { .midnightRose }
    private var todo: TodoStore { store.todo }
    private var isNotched: Bool { store.notchMetrics.hasNotch }

    private var displayedItems: [TodoItem] {
        let sorted = todo.sortedItems
        return uiState.showPendingOnly ? sorted.filter { !$0.isCompleted } : sorted
    }

    public var body: some View {
        HStack(spacing: isNotched ? 12 : IslandSpacing.md) {
            progressSummaryRail
            taskListColumn
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: isInputFocused) { _, focused in
            store.setEditingTodo(focused)
        }
        .onChange(of: store.isEditingTodo) { _, editing in
            if !editing && isInputFocused {
                isInputFocused = false
            }
        }
        .onDisappear {
            if isInputFocused || store.isEditingTodo {
                isInputFocused = false
                store.setEditingTodo(false)
            }
        }
    }

    // MARK: - Left Progress & Filter Rail

    private var progressSummaryRail: some View {
        let ratio = todo.totalCount > 0 ? max(0.03, todo.completionRatio) : 0.0
        let allDone = todo.totalCount > 0 && todo.pendingCount == 0
        let ringSize: CGFloat = isNotched ? 68 : 60

        return VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                (allDone ? IslandColors.statusSuccess : IslandColors.roseQuartz).opacity(0.18),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: ringSize * 0.72
                        )
                    )
                    .frame(width: ringSize + 14, height: ringSize + 14)

                Circle()
                    .stroke(IslandColors.obsidianControlTrack, lineWidth: 5)
                    .frame(width: ringSize, height: ringSize)

                if todo.totalCount > 0 {
                    Circle()
                        .trim(from: 0, to: ratio)
                        .stroke(
                            AngularGradient(
                                colors: allDone
                                    ? [IslandColors.statusSuccess, Color(hex: 0x86EFAC), IslandColors.statusSuccess]
                                    : [IslandColors.deepBerryGlow, IslandColors.roseQuartz, IslandColors.sakuraVelvet, IslandColors.champagneBlush, IslandColors.deepBerryGlow],
                                center: .center,
                                startAngle: .degrees(-90),
                                endAngle: .degrees(270)
                            ),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: ringSize, height: ringSize)
                        .shadow(color: (allDone ? IslandColors.statusSuccess : theme.primaryAccent).opacity(0.45), radius: 5, x: 0, y: 0)
                        .animation(IslandPhysics.tabSwitchSpring, value: ratio)
                }

                VStack(spacing: 1) {
                    if allDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(IslandColors.statusSuccess)
                        Text("已完成")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(IslandColors.statusSuccess.opacity(0.90))
                    } else {
                        Text("\(todo.completedCount)/\(todo.totalCount)")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(theme.textPrimary)
                            .islandTabularNumbers()
                        Text(todo.pendingCount == 0 ? "空清单" : "待办 \(todo.pendingCount)")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(todo.pendingCount > 0 ? theme.secondaryAccent : theme.textTertiary)
                            .islandTabularNumbers()
                    }
                }
            }
            .frame(height: ringSize + 6)

            // Compact filter toggle: 全部 / 未完成
            HStack(spacing: 4) {
                filterChip(title: "全部", isActive: !uiState.showPendingOnly) {
                    withAnimation(IslandPhysics.microSpring) { uiState.showPendingOnly = false }
                }
                filterChip(title: "未完成", isActive: uiState.showPendingOnly) {
                    withAnimation(IslandPhysics.microSpring) { uiState.showPendingOnly = true }
                }
            }

            if todo.completedCount > 0 {
                Button {
                    withAnimation(IslandPhysics.microSpring) {
                        todo.clearCompleted()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "trash")
                            .font(.system(size: 9, weight: .semibold))
                        Text("清已完成")
                            .font(.system(size: 9.5, weight: .medium))
                    }
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 22)
                    .background(
                        CapsulePillShape()
                            .fill(IslandColors.obsidianElevated)
                            .overlay(
                                CapsulePillShape()
                                    .strokeBorder(IslandColors.hairlineSubtle, lineWidth: 0.7)
                            )
                    )
                }
                .buttonStyle(IslandPressButtonStyle())
            } else {
                Text(todo.highPriorityPendingCount > 0 ? "含 \(todo.highPriorityPendingCount) 项重要待办" : "随时记录灵感与任务")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(todo.highPriorityPendingCount > 0 ? theme.secondaryAccent : theme.textTertiary)
                    .lineLimit(1)
                    .frame(height: 22)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(width: isNotched ? 148 : 132)
        .frame(maxHeight: .infinity)
        .islandCardSurface(cornerRadius: 16, isHighlighted: false)
    }

    private func filterChip(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? theme.textPrimary : theme.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 22)
                .islandPillSurface(isActive: isActive)
        }
        .buttonStyle(IslandPressButtonStyle())
    }

    // MARK: - Right Quick-Add + Task List Column

    private var taskListColumn: some View {
        VStack(spacing: 7) {
            quickAddBar

            if displayedItems.isEmpty {
                emptyTodoPlaceholder
            } else if store.isSnapshotMode || displayedItems.count <= 3 {
                VStack(spacing: 6) {
                    ForEach(displayedItems.prefix(3)) { item in
                        todoRow(item: item)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(displayedItems) { item in
                            todoRow(item: item)
                        }
                    }
                    .padding(.bottom, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var quickAddBar: some View {
        let canSubmit = !uiState.draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let barShape = SquircleCardShape(cornerRadius: 11)
        let isEditing = store.isEditingTodo && !store.isSnapshotMode

        return HStack(spacing: 7) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isEditing || canSubmit ? theme.primaryAccent : theme.secondaryAccent.opacity(0.75))

            if isEditing {
                TextField("添加一条待办，回车确认...", text: $uiState.draftTitle)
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
                        store.setEditingTodo(false)
                    }
            } else {
                Text(uiState.draftTitle.isEmpty ? "添加一条待办，回车确认..." : uiState.draftTitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(uiState.draftTitle.isEmpty ? theme.textTertiary : theme.textPrimary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !store.isSnapshotMode else { return }
                        store.setEditingTodo(true)
                    }
            }

            Button {
                withAnimation(IslandPhysics.microSpring) {
                    uiState.draftIsHighPriority.toggle()
                }
            } label: {
                Image(systemName: uiState.draftIsHighPriority ? "flag.fill" : "flag")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(uiState.draftIsHighPriority ? theme.primaryAccent : theme.textTertiary)
                    .frame(width: 22, height: 22)
                    .background(
                        Circle()
                            .fill(uiState.draftIsHighPriority ? theme.surfaceTint : Color.clear)
                    )
            }
            .buttonStyle(IslandPressButtonStyle())
            .help(uiState.draftIsHighPriority ? "已标为重要待办" : "标为重要待办")

            Button {
                submitDraft()
            } label: {
                Text("添加")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(canSubmit ? Color(hex: 0x0A0509) : theme.textTertiary)
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(
                        CapsulePillShape()
                            .fill(
                                canSubmit
                                    ? AnyShapeStyle(LinearGradient(colors: [IslandColors.roseQuartz, IslandColors.sakuraVelvet], startPoint: .leading, endPoint: .trailing))
                                    : AnyShapeStyle(IslandColors.obsidianElevated)
                            )
                    )
            }
            .buttonStyle(IslandPressButtonStyle())
            .disabled(!canSubmit)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(
            barShape.fill(isEditing ? Color(hex: 0xFF5E99, opacity: 0.08) : IslandColors.obsidianElevated)
        )
        .overlay(
            barShape.strokeBorder(
                isEditing ? theme.pillBorder : IslandColors.hairlineSubtle,
                lineWidth: isEditing ? 0.9 : 0.75
            )
        )
        .contentShape(barShape)
        .onTapGesture {
            guard !store.isSnapshotMode, !isEditing else { return }
            store.setEditingTodo(true)
        }
    }

    private func todoRow(item: TodoItem) -> some View {
        TodoRowView(
            item: item,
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
        VStack(spacing: 4) {
            Image(systemName: uiState.showPendingOnly ? "checkmark.seal.fill" : "checklist")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(uiState.showPendingOnly ? IslandColors.statusSuccess.opacity(0.80) : theme.secondaryAccent.opacity(0.65))
            Text(uiState.showPendingOnly ? "未完成待办已清空" : "暂无待办事项")
                .font(IslandTypography.body)
                .foregroundStyle(theme.textSecondary)
            Text(uiState.showPendingOnly ? "今天安排的任务都已经搞定了" : "点击上方输入框，随手记下要做的事")
                .font(IslandTypography.micro)
                .foregroundStyle(theme.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .islandCardSurface(cornerRadius: 14, isHighlighted: false)
    }

    private func submitDraft() {
        let priority: TodoPriority = uiState.draftIsHighPriority ? .high : .normal
        withAnimation(IslandPhysics.tabSwitchSpring) {
            if todo.addItem(title: uiState.draftTitle, priority: priority) != nil {
                uiState.draftTitle = ""
                uiState.draftIsHighPriority = false
            }
        }
        isInputFocused = false
        store.setEditingTodo(false)
    }
}

@MainActor
private final class TodoTabUIState: ObservableObject {
    @Published var draftTitle: String = ""
    @Published var draftIsHighPriority: Bool = false
    @Published var showPendingOnly: Bool = false
}

@MainActor
private final class TodoRowHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

private struct TodoRowView: View {
    let item: TodoItem
    let onToggleComplete: () -> Void
    let onTogglePriority: () -> Void
    let onRemove: () -> Void

    @StateObject private var hoverState = TodoRowHoverState()

    private var theme: IslandTheme { .midnightRose }

    var body: some View {
        HStack(spacing: 9) {
            // Animated Midnight Rose Checkbox
            Button(action: onToggleComplete) {
                ZStack {
                    Circle()
                        .fill(
                            item.isCompleted
                                ? AnyShapeStyle(LinearGradient(colors: [IslandColors.roseQuartz, IslandColors.sakuraVelvet], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(item.priority == .high ? IslandColors.roseQuartz.opacity(0.14) : Color.clear)
                        )
                        .frame(width: 18, height: 18)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    item.isCompleted
                                        ? Color.clear
                                        : (item.priority == .high ? IslandColors.roseQuartz.opacity(0.85) : IslandColors.hairlineBright),
                                    lineWidth: 1.25
                                )
                        )

                    if item.isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0x0A0509))
                    }
                }
                .contentShape(Circle().inset(by: -4))
            }
            .buttonStyle(IslandPressButtonStyle(pressScaleIntensity: 0.08))

            // Task Title
            Text(item.title)
                .font(.system(size: 12, weight: item.isCompleted ? .regular : .medium))
                .foregroundStyle(item.isCompleted ? theme.textTertiary : theme.textPrimary)
                .strikethrough(item.isCompleted, color: theme.textTertiary.opacity(0.8))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Priority flag + Delete controls
            HStack(spacing: 4) {
                if item.priority == .high && !item.isCompleted {
                    Button(action: onTogglePriority) {
                        HStack(spacing: 3) {
                            Image(systemName: "flag.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text("重要")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(theme.secondaryAccent)
                        .padding(.horizontal, 6.5)
                        .frame(height: 20)
                        .background(
                            CapsulePillShape()
                                .fill(theme.surfaceTint)
                                .overlay(
                                    CapsulePillShape()
                                        .strokeBorder(theme.pillBorder, lineWidth: 0.65)
                                )
                        )
                    }
                    .buttonStyle(IslandPressButtonStyle())
                    .help("取消重要标记")
                } else if hoverState.isHovered && !item.isCompleted {
                    Button(action: onTogglePriority) {
                        Image(systemName: "flag")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                            .islandFileActionButtonSurface(isHovered: false, isDestructive: false)
                    }
                    .buttonStyle(IslandPressButtonStyle())
                    .help("标为重要")
                }

                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(hoverState.isHovered ? theme.textSecondary : theme.textTertiary.opacity(0.65))
                        .islandFileActionButtonSurface(isHovered: false, isDestructive: false)
                }
                .buttonStyle(IslandPressButtonStyle())
                .help("删除待办")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .islandCardSurface(cornerRadius: 11, isHighlighted: hoverState.isHovered)
        .contentShape(SquircleCardShape(cornerRadius: 11))
        .onHover { hovering in
            withAnimation(IslandPhysics.microSpring) {
                hoverState.isHovered = hovering
            }
        }
    }
}
