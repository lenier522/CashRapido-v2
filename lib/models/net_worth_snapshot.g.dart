// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'net_worth_snapshot.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class NetWorthSnapshotAdapter extends TypeAdapter<NetWorthSnapshot> {
  @override
  final int typeId = 24;

  @override
  NetWorthSnapshot read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return NetWorthSnapshot(
      monthKey: fields[0] as String,
      value: fields[1] as double,
      recordedAt: fields[2] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, NetWorthSnapshot obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.monthKey)
      ..writeByte(1)
      ..write(obj.value)
      ..writeByte(2)
      ..write(obj.recordedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NetWorthSnapshotAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
