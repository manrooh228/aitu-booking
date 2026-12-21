import 'package:flutter/foundation.dart';

class Teacher {
  const Teacher(this.id, this.name, this.department, this.mine);
  final String id, name, department;
  final bool mine;
}

class Slot {
  Slot(
    this.id,
    this.teacher,
    this.start,
    this.minutes, {
    this.occupied = false,
  });
  final String id, teacher;
  final DateTime start;
  final int minutes;
  bool occupied;
}

class Appointment {
  Appointment(this.user, this.slot, this.teacher, {this.cancelled = false});
  final String user;
  final Slot slot;
  final Teacher teacher;
  final bool cancelled;
  String get status => cancelled
      ? 'Отменённые'
      : slot.start.isBefore(DateTime.now())
      ? 'Прошедшие'
      : 'Предстоящие';
}

class Message {
  Message(this.text, this.mine, this.time);
  final String text;
  final bool mine;
  final DateTime time;
}

class Conversation {
  Conversation(this.teacher, this.messages, this.unread);
  final Teacher teacher;
  final List<Message> messages;
  int unread;
}

abstract class ConsultationRepository extends ChangeNotifier {
  Future<List<Teacher>> teachers();
  Future<List<Slot>> slots(String teacher);
  Future<List<Appointment>> history(String user);
  Future<void> book(String user, Teacher teacher, Slot slot);
}

abstract class ChatRepository extends ChangeNotifier {
  Future<List<Conversation>> conversations(String user);
  Future<void> read(Conversation chat);
  Future<void> send(Conversation chat, String text);
}

const demoTeachers = [
  Teacher('1', 'Ислам Фийзрах', 'Software Engineering', true),
  Teacher('2', 'Алия Каримова', 'Database Systems', true),
  Teacher('3', 'Данияр Садыков', 'Algorithms', false),
];

class FakeConsultationRepository extends ConsultationRepository {
  FakeConsultationRepository(this.user) {
    final now = DateTime.now();
    for (final t in demoTeachers) {
      for (var day = 1; day <= 3; day++) {
        for (var i = 0; i < 3; i++) {
          available.add(
            Slot(
              '${t.id}-$day-$i',
              t.id,
              DateTime(now.year, now.month, now.day + day, 14, i * 30),
              10 + i * 10,
              occupied: i == 2,
            ),
          );
        }
      }
    }
    appointments.addAll([
      Appointment(
        user,
        Slot('past', '1', now.subtract(const Duration(days: 2)), 20),
        demoTeachers.first,
      ),
      Appointment(
        user,
        Slot('cancelled', '2', now.add(const Duration(days: 2)), 20),
        demoTeachers[1],
        cancelled: true,
      ),
    ]);
  }
  final String user;
  final available = <Slot>[];
  final appointments = <Appointment>[];
  Future<void> pause() =>
      Future<void>.delayed(const Duration(milliseconds: 250));
  @override
  Future<List<Teacher>> teachers() async {
    await pause();
    return demoTeachers;
  }

  @override
  Future<List<Slot>> slots(String teacher) async {
    await pause();
    return available.where((s) => s.teacher == teacher).toList();
  }

  @override
  Future<List<Appointment>> history(String user) async {
    await pause();
    return appointments.where((a) => a.user == user).toList();
  }

  @override
  Future<void> book(String user, Teacher teacher, Slot slot) async {
    await pause();
    if (user != this.user ||
        slot.teacher != teacher.id ||
        !available.contains(slot)) {
      throw StateError('Недоступная запись');
    }
    if (slot.occupied || slot.start.isBefore(DateTime.now())) {
      throw StateError('Слот уже занят');
    }
    slot.occupied = true;
    appointments.add(Appointment(user, slot, teacher));
    notifyListeners();
  }

}

class FakeChatRepository extends ChatRepository {
  FakeChatRepository(this.user);
  final String user;
  late final chats = List.generate(
    3,
    (i) => Conversation(demoTeachers[i], [
      if (i == 0)
        Message(
          'Здравствуйте! Есть свободное время завтра.',
          false,
          DateTime.now().subtract(const Duration(minutes: 15)),
        ),
      Message(
        [
          'Да, до встречи на консультации!',
          'Отправь, пожалуйста, схему БД.',
          'Спасибо, всё получил.',
        ][i],
        false,
        DateTime.now().subtract(Duration(minutes: 10 + i * 20)),
      ),
    ], [2, 1, 0][i]),
  );
  @override
  Future<List<Conversation>> conversations(String user) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return user == this.user ? chats : [];
  }

  @override
  Future<void> read(Conversation chat) async {
    chat.unread = 0;
    notifyListeners();
  }

  @override
  Future<void> send(Conversation chat, String text) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (text.trim().isEmpty) return;
    chat.messages.add(Message(text.trim(), true, DateTime.now()));
    notifyListeners();
  }
}
