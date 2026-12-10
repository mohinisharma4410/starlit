import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/onboarding/data/city_search.dart';

void main() {
  final all = parseCities(File(citiesAsset).readAsStringSync());
  List<String> top(String q, [int n = 3]) => [for (final p in searchCities(all, q, limit: n)) p.label];

  test('dataset loads with Indian states and IST everywhere in India', () {
    expect(all.length, greaterThan(12000));
    final india = all.where((c) => c.place.countryCode == 'IN').toList();
    expect(india.length, greaterThan(6000));
    expect(india.every((c) => c.place.tz == 'Asia/Kolkata'), isTrue);
    expect(india.every((c) => c.place.region != 'India'), isTrue);
  });

  test('exact and prefix matches, Indian places first', () {
    expect(top('jaipur').first, 'Jaipur, Rajasthan');
    expect(top('delhi').first, 'Delhi, Delhi');
    expect(top('hyderabad'), ['Hyderabad, Telangana', 'Hyderabad, Pakistan']);
  });

  test('old city names still work', () {
    expect(top('bangalore').first, 'Bengaluru, Karnataka');
    expect(top('bang').first, 'Bengaluru, Karnataka');
    expect(top('bombay').first, 'Mumbai, Maharashtra');
    expect(top('gurgaon').first, 'Gurugram, Haryana');
    expect(top('trichy').first, 'Tiruchirappalli, Tamil Nadu');
  });

  test('"town, state" narrows by region; world cities are there for NRIs', () {
    expect(top('kalka, him'), ['Kalka, Himachal Pradesh']);
    expect(top('hyderabad, pak'), ['Hyderabad, Pakistan']);
    expect(top('london').first, 'London, United Kingdom');
  });

  test('empty query returns nothing', () {
    expect(searchCities(all, '   '), isEmpty);
  });
}
