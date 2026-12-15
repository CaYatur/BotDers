import 'package:flutter_test/flutter_test.dart';
import 'package:bot_ders/services/text_matcher.dart';

void main() {
  int? v(String s, {int? min, int? max}) => TextMatcher.parseNumberLoose(s, min: min, max: max)?.value;
  bool? sure(String s) => TextMatcher.parseNumberLoose(s)?.sure;

  test('kesin okunan sayılar', () {
    expect(v('10'), 10);
    expect(v('Bence 3'), 3);
    expect(v('cevap üç'), 3);
    expect(v('on iki'), 12);
    expect(sure('dört'), true);
  });

  test('ölçülen yanlış yazımlar', () {
    expect(v('Sofer'), 0);
    expect(v('Dolt.'), 4);
    expect(v('Lert'), 4);
    expect(v('Tekiz'), 8);
    expect(v('Takos.'), 9);
    expect(v('Uç'), 3);
    expect(v('Bışşşşş'), 3);
    expect(v('Cevapuş'), 3);
    expect(v('Cevapruç'), 3);
    expect(v('Tanbeş'), 15);
    expect(v('Tan beş.'), 15);
    expect(v('Kombes'), 15);
    expect(v("O'niki"), 12);
    expect(v('O niki.'), 12);
    expect(v('Aniki'), 12);
    expect(v('Yermi.'), 20);
    expect(v('Pong'), 10);
  });

  test('gerçek kelime olabilenler sorulur', () {
    expect(v('Dış'), 3);
    expect(sure('Dış'), false);
    expect(v('Peki.'), 2);
    expect(sure('Peki.'), false);
    expect(v('Ban'), 10);
    expect(sure('Ban'), false);
  });

  test('aralık dışı tahminler atılır', () {
    expect(v('Ban', max: 5), isNull);
    expect(v('Tanbeş', max: 10), isNull);
  });

  test('sayı olmayan cümleler', () {
    expect(v('bugün hava çok güzel değil mi'), isNull);
    expect(v('evet'), isNull);
    expect(v('merhaba'), isNull);
    expect(v('hayır'), isNull);
  });

  test('metin cevabı benzerliği', () {
    expect(TextMatcher.answerScore('balık', 'Balık'), 1);
    expect(TextMatcher.answerScore('bence balık', 'balık'), 1);
    expect(TextMatcher.answerScore('palık', 'balık'), greaterThan(0.75));
    expect(TextMatcher.answerScore('kedi', 'balık'), lessThan(0.5));
    expect(TextMatcher.answerScore('bence şemsiyedir', 'şemsiye'), greaterThan(0.8));
  });
}
