import SwiftUI

// MARK: - Payment requests list

struct PaymentRequestsView: View {
    @EnvironmentObject var wallet: WalletService

    private var pendingOutgoing: [PaymentRequest] {
        wallet.paymentRequests.filter { $0.isOutgoing && $0.status == .pending }
    }
    private var pendingIncoming: [PaymentRequest] {
        wallet.paymentRequests.filter { !$0.isOutgoing && $0.status == .pending }
    }
    private var sentHistory: [PaymentRequest] {
        wallet.paymentRequests.filter { $0.isOutgoing && $0.status != .pending }
    }
    private var receivedHistory: [PaymentRequest] {
        wallet.paymentRequests.filter { !$0.isOutgoing && $0.status != .pending }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        wallet.screen = .paymentRequest
                    } label: {
                        Label("New Request", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .bold()
                    }
                }

                if !pendingOutgoing.isEmpty {
                    Section {
                        ForEach(pendingOutgoing) { pr in
                            PaymentRequestItemView(request: pr)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        Task { await wallet.cancelPaymentRequest(id: pr.id) }
                                    } label: {
                                        Label("Cancel", systemImage: "xmark.circle")
                                    }
                                }
                        }
                    } header: {
                        PRSectionHeader(title: "Pending Requests", count: pendingOutgoing.count, color: .orange)
                    }
                }

                if !pendingIncoming.isEmpty {
                    Section {
                        ForEach(pendingIncoming) { pr in
                            Button {
                                wallet.reviewStoredRequest(pr)
                            } label: {
                                PaymentRequestItemView(request: pr)
                            }
                            .foregroundStyle(.primary)
                        }
                    } header: {
                        PRSectionHeader(title: "Awaiting Your Response", count: pendingIncoming.count, color: .purple)
                    }
                }

                if !sentHistory.isEmpty {
                    Section("Sent") {
                        ForEach(sentHistory) { pr in
                            PaymentRequestItemView(request: pr)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        wallet.deletePaymentRequest(id: pr.id)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }

                if !receivedHistory.isEmpty {
                    Section("Received") {
                        ForEach(receivedHistory) { pr in
                            PaymentRequestItemView(request: pr)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        wallet.deletePaymentRequest(id: pr.id)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }

                if wallet.paymentRequests.isEmpty {
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: "creditcard")
                                .font(.system(size: 48))
                                .foregroundStyle(.secondary)
                            Text("No payment requests yet")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    }
                }
            }
            .navigationTitle("Payment Requests")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { wallet.screen = .overview }
                }
            }
        }
    }
}

private struct PRSectionHeader: View {
    let title: String
    let count: Int
    let color: Color

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(count)")
                .font(.caption.bold())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(color)
                .foregroundStyle(.white)
                .clipShape(Capsule())
        }
    }
}

// MARK: - Request row

struct PaymentRequestItemView: View {
    @EnvironmentObject var wallet: WalletService
    let request: PaymentRequest
    @State private var copied = false

    private var counterpartyDisplay: String {
        if request.isOutgoing {
            let label = wallet.contacts.first(where: { $0.address == request.payerAddress })?.label ?? ""
            return label.isEmpty
                ? (request.payerAddress.prefix(12) + "…" + request.payerAddress.suffix(6))
                : label
        } else {
            let name = request.requesterName.isEmpty
                ? (wallet.contacts.first(where: { $0.address == request.requesterAddress })?.label ?? "")
                : request.requesterName
            return name.isEmpty
                ? (request.requesterAddress.prefix(12) + "…" + request.requesterAddress.suffix(6))
                : name
        }
    }

    private var expiryText: String? {
        guard request.status == .pending && request.expiresAt > 0 else { return nil }
        let remaining = request.expiresAt - Int64(Date().timeIntervalSince1970)
        if remaining <= 0 { return "Expired" }
        let hours = remaining / 3600
        let minutes = (remaining % 3600) / 60
        return hours > 0 ? "Expires in \(hours)h \(minutes)m" : "Expires in \(minutes)m"
    }

    private var statusColor: Color {
        switch request.status {
        case .pending: return .orange
        case .accepted, .paid: return .green
        case .declined, .cancelled: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.isOutgoing ? "To" : "From")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(counterpartyDisplay)
                        .font(.subheadline)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(request.amountSats.timeDisplay) TIME")
                        .font(.headline)
                    Text(request.status.rawValue)
                        .font(.caption.bold())
                        .foregroundStyle(statusColor)
                }
            }

            if !request.memo.isEmpty {
                Text(request.memo)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                if let expiry = expiryText {
                    Label(expiry, systemImage: "clock")
                        .font(.caption2)
                        .foregroundStyle(expiry == "Expired" ? .red : .secondary)
                }

                if request.isOutgoing && request.status == .pending {
                    if request.delivered {
                        Label(
                            request.viewed ? "Seen" : "Delivered",
                            systemImage: request.viewed ? "eye.fill" : "checkmark.circle"
                        )
                        .font(.caption2)
                        .foregroundStyle(request.viewed ? .blue : .secondary)
                    } else {
                        Label("Queued", systemImage: "clock.arrow.circlepath")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if !request.isOutgoing && request.status == .pending {
                    Label("Tap to review", systemImage: "hand.tap")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                }
            }

            if !request.paidTxid.isEmpty {
                HStack(spacing: 4) {
                    Text("Paid: \(request.paidTxid.prefix(16))…")
                        .font(.caption2)
                        .foregroundStyle(.green)
                    Button {
                        UIPasteboard.general.string = request.paidTxid
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.caption2)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Create form

struct PaymentRequestFormView: View {
    @EnvironmentObject var wallet: WalletService
    @State private var fromAddressIdx = 0
    @State private var payerAddress = ""
    @State private var amountText = ""
    @State private var requesterName = ""
    @State private var memo = ""
    @State private var isLoading = false
    @State private var contactSearch = ""
    @State private var showContacts = false

    private var nonOwnedContacts: [Contact] {
        let q = contactSearch.lowercased()
        return wallet.contacts.filter { !$0.isOwned }.filter {
            q.isEmpty
                || $0.label.lowercased().contains(q)
                || $0.name.lowercased().contains(q)
                || $0.address.lowercased().contains(q)
        }
    }

    private var amountSats: Int64? {
        guard let d = Double(amountText), d > 0 else { return nil }
        return Int64(d * 100_000_000)
    }

    var body: some View {
        NavigationStack {
            Form {
                if wallet.addresses.count > 1 {
                    Section("Receive To") {
                        Picker("Address", selection: $fromAddressIdx) {
                            ForEach(wallet.addresses.indices, id: \.self) { idx in
                                let a = wallet.addresses[idx]
                                Text(a.prefix(12) + "…" + a.suffix(6))
                                    .font(.system(.caption, design: .monospaced))
                                    .tag(idx)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.wheel)
                        .frame(height: 100)
                        .clipped()
                    }
                }

                if !wallet.contacts.filter({ !$0.isOwned }).isEmpty {
                    Section {
                        DisclosureGroup(isExpanded: $showContacts) {
                            TextField("Search contacts", text: $contactSearch)
                                .autocorrectionDisabled()
                            ForEach(nonOwnedContacts.prefix(20)) { contact in
                                Button {
                                    payerAddress = contact.address
                                    showContacts = false
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            let displayName = contact.label.isEmpty ? contact.name : contact.label
                                            if !displayName.isEmpty {
                                                Text(displayName)
                                                    .foregroundStyle(.primary)
                                                    .font(.subheadline)
                                            }
                                            Text(contact.address.prefix(12) + "…" + contact.address.suffix(6))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .fontDesign(.monospaced)
                                        }
                                        Spacer()
                                        if payerAddress == contact.address {
                                            Image(systemName: "checkmark")
                                                .foregroundStyle(.blue)
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Pick from contacts", systemImage: "person.2")
                        }
                    }
                }

                Section("Request From") {
                    HStack {
                        TextField("Payer address (TIME1…)", text: $payerAddress)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .font(.system(.body, design: .monospaced))
                        Button {
                            wallet.screen = .paymentRequestQrScanner
                        } label: {
                            Image(systemName: "qrcode.viewfinder")
                        }
                    }
                }

                Section {
                    TextField("Your name (optional)", text: $requesterName)
                        .autocorrectionDisabled()
                } header: {
                    Text("Your Name")
                } footer: {
                    Text("Shown to the payer so they know who is requesting.")
                }

                Section("Amount") {
                    HStack {
                        TextField("0.00000000", text: $amountText)
                            .keyboardType(.decimalPad)
                        Text("TIME").foregroundStyle(.secondary)
                    }
                    if let amt = amountSats {
                        HStack {
                            Text("Estimated fee for payer")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(FeeSchedule.default.calculateFee(sendAmount: amt).timeDisplay) TIME")
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption)
                    }
                }

                Section("Memo (optional)") {
                    TextField("What is this for?", text: $memo)
                }

                Section {
                    Button {
                        guard let amt = amountSats else { return }
                        isLoading = true
                        Task {
                            await wallet.sendPaymentRequest(
                                payerAddress: payerAddress,
                                amount: amt,
                                memo: memo,
                                requesterName: requesterName,
                                fromAddressIdx: fromAddressIdx
                            )
                            isLoading = false
                        }
                    } label: {
                        if isLoading {
                            ProgressView()
                        } else {
                            Text("Send Request")
                                .frame(maxWidth: .infinity)
                                .bold()
                        }
                    }
                    .disabled(!Address.isValid(payerAddress) || amountSats == nil || isLoading)
                }
            }
            .navigationTitle("Payment Request")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { wallet.screen = .overview }
                }
            }
            .onAppear {
                if !wallet.scannedAddress.isEmpty {
                    payerAddress = wallet.scannedAddress
                    wallet.scannedAddress = ""
                }
            }
        }
    }
}

// MARK: - Review screen

struct PaymentRequestReviewView: View {
    @EnvironmentObject var wallet: WalletService

    var body: some View {
        NavigationStack {
            if let req = wallet.incomingPaymentRequest {
                let fee = FeeSchedule.default.calculateFee(sendAmount: req.amountSats)
                let total = req.amountSats + fee
                let hasBalance = wallet.balance.total >= total

                ScrollView {
                    VStack(spacing: 24) {
                        Image(systemName: "creditcard.fill")
                            .font(.system(size: 60))
                            .foregroundStyle(.purple)
                            .padding(.top)

                        VStack(spacing: 8) {
                            Text("Payment Request")
                                .font(.title2.bold())
                            if !req.requesterName.isEmpty {
                                Text("from \(req.requesterName)")
                                    .foregroundStyle(.secondary)
                            }
                            Text(req.requesterAddress.prefix(16) + "…" + req.requesterAddress.suffix(6))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fontDesign(.monospaced)
                                .textSelection(.enabled)
                        }

                        VStack(spacing: 10) {
                            PRAmountRow(label: "Amount", value: req.amountSats)
                            PRAmountRow(label: "Fee", value: fee, secondary: true)
                            Divider()
                            PRAmountRow(label: "Total", value: total, bold: true)
                        }
                        .padding()
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(16)
                        .padding(.horizontal)

                        if !req.memo.isEmpty {
                            Text(req.memo)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                        }

                        if !hasBalance {
                            Label("Insufficient balance", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                        }

                        HStack(spacing: 16) {
                            Button {
                                Task { await wallet.declinePaymentRequest(id: req.id) }
                            } label: {
                                Text("Decline")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)

                            Button {
                                Task { await wallet.acceptPaymentRequest(id: req.id) }
                            } label: {
                                Text("Pay \(req.amountSats.timeDisplay) TIME")
                                    .frame(maxWidth: .infinity)
                                    .bold()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!hasBalance)
                        }
                        .padding(.horizontal)

                        Spacer(minLength: 32)
                    }
                }
                .navigationTitle("Incoming Request")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Back") { wallet.screen = .paymentRequests }
                    }
                }
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.green)
                    Text("Request handled")
                        .font(.title3)
                    Button("Done") { wallet.screen = .paymentRequests }
                        .buttonStyle(.borderedProminent)
                }
                .navigationTitle("Done")
            }
        }
    }
}

private struct PRAmountRow: View {
    let label: String
    let value: Int64
    var secondary: Bool = false
    var bold: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(secondary ? .secondary : .primary)
                .fontWeight(bold ? .bold : .regular)
            Spacer()
            Text("\(value.timeDisplay) TIME")
                .foregroundStyle(secondary ? .secondary : .primary)
                .fontWeight(bold ? .bold : .regular)
        }
    }
}
