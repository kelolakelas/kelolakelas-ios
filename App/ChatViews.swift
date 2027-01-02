import SwiftUI
import KelolaKelasCore

struct ChatInboxView: View {
    @ObservedObject var controller: ChatController
    let currentUserId: String
    let isTenant: Bool
    var onCreateStaffChat: (() -> Void)?

    @State private var composerText = ""

    var body: some View {
        Group {
            if let active = controller.activeConversation {
                VStack(spacing: 0) {
                    if let err = controller.errorMessage {
                        FeedbackBanner(message: err, isError: true)
                            .padding(.horizontal)
                            .padding(.top, 8)
                    }
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 8) {
                                if controller.hasMoreOlderMessages {
                                    Button("Muat pesan lebih lama") {
                                        Task { await controller.loadOlderMessages() }
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                ForEach(controller.messages) { msg in
                                    let isSystem = msg.senderKind == "system" || msg.senderUserId == nil
                                    let isMine = msg.senderUserId == currentUserId && !isSystem
                                    HStack {
                                        if isMine { Spacer() }
                                        VStack(alignment: .leading, spacing: 2) {
                                            if isSystem {
                                                Text("Notifikasi Sistem")
                                                    .font(.caption2.bold())
                                                    .foregroundStyle(KelolaKelasColors.warningText)
                                            }
                                            Text(msg.body)
                                                .font(.body)
                                        }
                                        .padding(10)
                                        .background(
                                            isSystem ? KelolaKelasColors.warningBg
                                            : isMine ? KelolaKelasColors.lightActiveTint
                                            : Color(.secondarySystemBackground)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        if !isMine { Spacer() }
                                    }
                                    .id(msg.id)
                                }
                            }
                            .padding()
                        }
                        .onChange(of: controller.messages.count) { _, _ in
                            if let lastId = controller.messages.last?.id {
                                withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                            }
                        }
                    }

                    if active.isReadOnlyNotification {
                        FeedbackBanner(message: "Ruang notifikasi sistem hanya dapat dibaca.", isError: false)
                            .padding()
                    } else {
                        HStack {
                            TextField("Tulis pesan...", text: $composerText, axis: .vertical)
                                .textFieldStyle(.roundedBorder)
                                .lineLimit(1...4)
                            Button {
                                let text = composerText
                                Task {
                                    if await controller.sendText(conversationId: active.id, rawText: text) {
                                        composerText = ""
                                    }
                                }
                            } label: {
                                Image(systemName: "paperplane.fill")
                            }
                            .disabled(composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding()
                    }
                }
                .navigationTitle(conversationTitle(active))
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Kembali") { controller.closeActiveConversation() }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            Task { await controller.openConversation(active.id) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
                .onAppear {
                    composerText = controller.draftsByConversation[active.id]?.text ?? ""
                }
            } else {
                List {
                    if let err = controller.errorMessage {
                        FeedbackBanner(message: err, isError: true)
                    }
                    if isTenant, let onCreateStaffChat {
                        Button(action: onCreateStaffChat) {
                            Label("Mulai Chat Admin Internal", systemImage: "plus.bubble")
                        }
                    }
                    if controller.conversations.isEmpty && !controller.isLoading {
                        EmptyStateCard(title: "Belum ada percakapan", subtitle: "Pesan dan notifikasi akan tampil di sini.")
                    } else {
                        ForEach(controller.conversations) { conv in
                            Button {
                                Task { await controller.openConversation(conv.id) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(conversationTitle(conv)).font(.headline).foregroundStyle(.primary)
                                        Text(conv.lastMessage?.body ?? "Belum ada pesan")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                    Spacer()
                                    if conv.unreadCount > 0 {
                                        StatusBadge(conv.unreadCount > 99 ? "99+" : "\(conv.unreadCount)", tone: .warning)
                                    }
                                }
                            }
                        }
                        PaginationFooter(hasMore: controller.hasMoreConversations, isLoading: controller.isLoading) {
                            Task { await controller.loadMoreConversations() }
                        }
                    }
                }
                .navigationTitle("Chat")
                .refreshable { await controller.loadInbox(page: 1) }
            }
        }
    }

    private func conversationTitle(_ conv: ConversationDTO) -> String {
        switch conv.kind {
        case "staff": return "Chat Admin Internal"
        case "schedule_request": return "Permintaan Jadwal Privat"
        case "report": return "Diskusi Laporan Siswa"
        case "notification": return "Notifikasi Sistem"
        default: return "Percakapan"
        }
    }
}
