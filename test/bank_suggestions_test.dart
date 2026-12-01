import 'package:flutter_test/flutter_test.dart';
import 'package:mare/core/cycle.dart';
import 'package:mare/data/finance.dart';
import 'package:mare/data/models.dart';
import 'package:mare/data/native_bridge.dart';
import 'package:mare/data/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('endDateForInstallments ativa exatamente N ciclos e encerra depois', () {
    const startDay = 10;
    final purchaseDate = DateTime(2026, 12, 5); // Ciclo Nov 10 .. Dez 9
    final startCycle = Cycle.of(purchaseDate, startDay);
    final end = endDateForInstallments(purchaseDate, 3, startDay);

    expect(installmentsBetween(purchaseDate, end, startDay), 3);

    final data = AppData(
      cycleStartDay: startDay,
      expenses: [
        Expense(
          name: 'Amazon',
          cents: 10000,
          categoryId: 'compras',
          date: startCycle.start,
          recurrence: Recurrence.monthly,
          endDate: end,
        ),
      ],
    );
    final f = Finance(data, now: purchaseDate);
    final c1 = startCycle;
    final c2 = c1.next(startDay);
    final c3 = c2.next(startDay);
    final c4 = c3.next(startDay);

    expect(f.expensesTotal(c1), 10000);
    expect(f.expensesTotal(c2), 10000);
    expect(f.expensesTotal(c3), 10000);
    expect(f.expensesTotal(c4), 0);
  });

  test('BankNotifications casa cartão por final (last4), salva parcelas e fallback Compra', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.load();
    final card1 = PayCard(
      name: 'Nubank Físico',
      last4: '1111',
      color: 0xFF820AD1,
    );
    final card2 = PayCard(
      name: 'Nubank Virtual',
      last4: '5594',
      color: 0xFF820AD1,
    );
    store.saveCard(card1);
    store.saveCard(card2);

    final uberItem = BankSuggestion(
      id: 's1',
      name: 'Uber',
      nameDetected: true,
      cents: 1653,
      installments: 1,
      cardLast4: '5594',
      paymentMethod: 'Crédito',
      bankName: 'Nubank',
      timestamp: DateTime(2026, 11, 26, 18, 47),
    );

    final err1 = BankNotifications.saveSuggestion(store, uberItem);
    expect(err1, isNull);
    expect(store.data.expenses.last.name, 'Uber');
    expect(store.data.expenses.last.cardId, card2.id);
    expect(store.data.expenses.last.categoryId, 'transporte');
    expect(store.data.expenses.last.isRecurring, isFalse);

    final parceladoItem = BankSuggestion(
      id: 's2',
      name: 'Compra',
      nameDetected: false,
      cents: 30000,
      installments: 3,
      cardLast4: '1111',
      paymentMethod: 'Crédito',
      bankName: 'Nubank',
      timestamp: DateTime(2026, 12, 1, 14, 0),
    );
    expect(parceladoItem.needsName, isTrue);

    final err2 = BankNotifications.saveSuggestion(store, parceladoItem);
    expect(err2, isNull);
    final saved = store.data.expenses.last;
    expect(saved.name, 'Compra');
    expect(saved.cents, 10000);
    expect(saved.cardId, card1.id);
    expect(saved.isRecurring, isTrue);
    expect(saved.endDate, isNotNull);
    expect(
      installmentsBetween(saved.date, saved.endDate!, store.data.cycleStartDay),
      3,
    );

    store.setExperimental(liveNotifications: true);
    final roundTrip = AppData.fromJson(store.data.toJson());
    expect(roundTrip.expLiveNotifications, isTrue);
  });
}
