// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'models.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class CategoryAdapter extends TypeAdapter<Category> {
  @override
  final int typeId = 0;

  @override
  Category read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Category(
      id: fields[0] as String,
      name: fields[1] as String,
      iconCode: fields[2] as int,
      colorValue: fields[3] as int,
      isCustom: fields[4] as bool,
      monthlyBudget: fields[5] as double?,
      type: fields[6] == null ? 'both' : fields[6] as String,
    );
  }

  @override
  void write(BinaryWriter writer, Category obj) {
    writer
      ..writeByte(7)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.iconCode)
      ..writeByte(3)
      ..write(obj.colorValue)
      ..writeByte(4)
      ..write(obj.isCustom)
      ..writeByte(5)
      ..write(obj.monthlyBudget)
      ..writeByte(6)
      ..write(obj.type);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class InternalTransactionAdapter extends TypeAdapter<InternalTransaction> {
  @override
  final int typeId = 1;

  @override
  InternalTransaction read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return InternalTransaction(
      id: fields[0] as String,
      amount: fields[1] as double,
      currency: fields[2] as String,
      categoryId: fields[3] as String,
      date: fields[4] as DateTime,
      title: fields[5] as String,
      cardId: fields[6] as String?,
      receiptImageFileName: fields[7] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, InternalTransaction obj) {
    final String? receiptImageFileName = obj.receiptImageFileName;
    final bool hasReceipt =
        receiptImageFileName != null && receiptImageFileName.isNotEmpty;

    writer
      ..writeByte(hasReceipt ? 8 : 7)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.amount)
      ..writeByte(2)
      ..write(obj.currency)
      ..writeByte(3)
      ..write(obj.categoryId)
      ..writeByte(4)
      ..write(obj.date)
      ..writeByte(5)
      ..write(obj.title)
      ..writeByte(6)
      ..write(obj.cardId);

    if (hasReceipt) {
      writer
        ..writeByte(7)
        ..write(receiptImageFileName);
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InternalTransactionAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class AccountCardAdapter extends TypeAdapter<AccountCard> {
  @override
  final int typeId = 2;

  @override
  AccountCard read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return AccountCard(
      id: fields[0] as String,
      name: fields[1] as String,
      balance: fields[2] as double,
      currency: fields[3] as String,
      cardNumber: fields[4] as String,
      expiryDate: fields[5] as String,
      colorValue: fields[6] as int,
      isLocked: fields[7] as bool,
      pin: fields[8] as String?,
      spendingLimit: fields[9] as double?,
      bankName: fields[10] as String?,
      isCash: fields[11] == null ? false : fields[11] as bool,
      accountType: fields[12] == null ? 'current' : fields[12] as String?,
      interestEnabled: fields[13] == null ? false : fields[13] as bool,
      interestRateEA: fields[14] as double?,
      interestFrequency: fields[15] as String?,
      nextInterestAt: fields[16] as DateTime?,
      creditLimit: fields[17] as double?,
      cutoffDay: fields[18] as int?,
      paymentDueDay: fields[19] as int?,
      annualInterestRate: fields[20] as double?,
      monthlyManagementFee: fields[21] as double?,
    );
  }

  @override
  void write(BinaryWriter writer, AccountCard obj) {
    writer
      ..writeByte(22)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.balance)
      ..writeByte(3)
      ..write(obj.currency)
      ..writeByte(4)
      ..write(obj.cardNumber)
      ..writeByte(5)
      ..write(obj.expiryDate)
      ..writeByte(6)
      ..write(obj.colorValue)
      ..writeByte(7)
      ..write(obj.isLocked)
      ..writeByte(8)
      ..write(obj.pin)
      ..writeByte(9)
      ..write(obj.spendingLimit)
      ..writeByte(10)
      ..write(obj.bankName)
      ..writeByte(11)
      ..write(obj.isCash)
      ..writeByte(12)
      ..write(obj.accountType)
      ..writeByte(13)
      ..write(obj.interestEnabled)
      ..writeByte(14)
      ..write(obj.interestRateEA)
      ..writeByte(15)
      ..write(obj.interestFrequency)
      ..writeByte(16)
      ..write(obj.nextInterestAt)
      ..writeByte(17)
      ..write(obj.creditLimit)
      ..writeByte(18)
      ..write(obj.cutoffDay)
      ..writeByte(19)
      ..write(obj.paymentDueDay)
      ..writeByte(20)
      ..write(obj.annualInterestRate)
      ..writeByte(21)
      ..write(obj.monthlyManagementFee);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountCardAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ChatMessageAdapter extends TypeAdapter<ChatMessage> {
  @override
  final int typeId = 15;

  @override
  ChatMessage read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ChatMessage(
      role: fields[0] as String,
      text: fields[1] as String,
      timestamp: fields[2] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, ChatMessage obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.role)
      ..writeByte(1)
      ..write(obj.text)
      ..writeByte(2)
      ..write(obj.timestamp);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatMessageAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ChatConversationAdapter extends TypeAdapter<ChatConversation> {
  @override
  final int typeId = 16;

  @override
  ChatConversation read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ChatConversation(
      id: fields[0] as String,
      title: fields[1] as String,
      createdAt: fields[2] as DateTime,
      updatedAt: fields[3] as DateTime,
      messages: (fields[4] as List).cast<ChatMessage>(),
    );
  }

  @override
  void write(BinaryWriter writer, ChatConversation obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.createdAt)
      ..writeByte(3)
      ..write(obj.updatedAt)
      ..writeByte(4)
      ..write(obj.messages);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatConversationAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
