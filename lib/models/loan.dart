enum LoanType { lent, borrowed }

class Loan {
  final String id;
  final String personName;
  final String personPhone;
  final double amount;
  final DateTime? dueDate;
  final LoanType type;
  final bool isPaid;
  final String? accountId;
  final String? note;

  Loan({
    required this.id,
    required this.personName,
    this.personPhone = '',
    required this.amount,
    this.dueDate,
    required this.type,
    this.isPaid = false,
    this.accountId,
    this.note,
  });

  factory Loan.fromMap(Map<String, dynamic> data) {
    final rawDue = data['dueDate'];
    return Loan(
      id: data['id'] ?? '',
      personName: data['personName'] ?? 'Unknown',
      personPhone: data['personPhone'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      dueDate: rawDue != null && rawDue.toString().isNotEmpty
          ? DateTime.tryParse(rawDue.toString())
          : null,
      type: data['type'] == 'LENT' ? LoanType.lent : LoanType.borrowed,
      isPaid: data['isPaid'] ?? false,
      accountId: data['accountId'],
      note: data['note'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'personName': personName,
      'personPhone': personPhone,
      'amount': amount,
      'dueDate': dueDate?.toIso8601String(),
      'type': type == LoanType.lent ? 'LENT' : 'BORROWED',
      'isPaid': isPaid,
      'accountId': accountId,
      'note': note,
    };
  }
}
