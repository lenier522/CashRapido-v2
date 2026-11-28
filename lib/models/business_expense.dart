import 'package:hive/hive.dart';

class BusinessExpense {
  /// Valor centinela para distinguir "no cambiar" de "borrar" en [copyWith].
  static const Object _unset = Object();

  final String id;
  final String businessId;
  final double amount;
  final String category; // Rent, Utilities, Supplies, Salaries, etc.
  final String description;
  final String currency;
  final DateTime date;

  /// Nombre del archivo de la foto del recibo dentro de la carpeta local de
  /// recibos. Es `null` cuando el gasto no tiene imagen.
  ///
  /// Se guarda sólo el nombre (no la ruta absoluta) porque la carpeta de
  /// documentos cambia entre instalaciones, sobre todo en iOS.
  final String? receiptImageFileName;

  BusinessExpense({
    required this.id,
    required this.businessId,
    required this.amount,
    required this.category,
    required this.description,
    required this.currency,
    required this.date,
    this.receiptImageFileName,
  });

  /// Omite [receiptImageFileName] para conservar la foto actual o pásalo como
  /// `null` para quitarla.
  BusinessExpense copyWith({
    String? id,
    String? businessId,
    double? amount,
    String? category,
    String? description,
    String? currency,
    DateTime? date,
    Object? receiptImageFileName = _unset,
  }) {
    return BusinessExpense(
      id: id ?? this.id,
      businessId: businessId ?? this.businessId,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      description: description ?? this.description,
      currency: currency ?? this.currency,
      date: date ?? this.date,
      receiptImageFileName: identical(receiptImageFileName, _unset)
          ? this.receiptImageFileName
          : receiptImageFileName as String?,
    );
  }
}

class BusinessExpenseAdapter extends TypeAdapter<BusinessExpense> {
  @override
  final int typeId = 13;

  @override
  BusinessExpense read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final String? receiptImageFileName = fields[7] as String?;
    return BusinessExpense(
      id: fields[0] as String,
      businessId: fields[1] as String,
      amount: fields[2] as double,
      category: fields[3] as String,
      description: fields[4] as String,
      currency: fields[5] as String,
      date: fields[6] as DateTime,
      receiptImageFileName:
          (receiptImageFileName == null || receiptImageFileName.isEmpty)
          ? null
          : receiptImageFileName,
    );
  }

  @override
  void write(BinaryWriter writer, BusinessExpense obj) {
    final String? receiptImageFileName = obj.receiptImageFileName;
    final bool hasReceipt =
        receiptImageFileName != null && receiptImageFileName.isNotEmpty;

    writer
      ..writeByte(hasReceipt ? 8 : 7)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.businessId)
      ..writeByte(2)
      ..write(obj.amount)
      ..writeByte(3)
      ..write(obj.category)
      ..writeByte(4)
      ..write(obj.description)
      ..writeByte(5)
      ..write(obj.currency)
      ..writeByte(6)
      ..write(obj.date);

    if (hasReceipt) {
      writer
        ..writeByte(7)
        ..write(receiptImageFileName);
    }
  }
}
