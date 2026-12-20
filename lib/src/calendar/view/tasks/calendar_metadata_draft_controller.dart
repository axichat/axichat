// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'package:axichat/src/calendar/models/calendar_ics_meta.dart';
import 'package:flutter/widgets.dart';

class CalendarMetadataDraftController extends ChangeNotifier {
  CalendarMetadataDraftController({
    List<String> categories = const [],
    String? url,
    CalendarGeo? geo,
  }) {
    reset(categories: categories, url: url, geo: geo);
  }

  final TextEditingController pendingCategory = TextEditingController();
  final TextEditingController urlInput = TextEditingController();
  final TextEditingController latitudeInput = TextEditingController();
  final TextEditingController longitudeInput = TextEditingController();
  final FocusNode latitudeFocus = FocusNode();
  final FocusNode longitudeFocus = FocusNode();
  final List<TextEditingController> _categoryEntries = [];
  TextEditingController? _editingCategory;
  List<String> _initialCategories = const [];
  String? _initialUrl;
  CalendarGeo? _initialGeo;
  bool _validationRequested = false;

  List<TextEditingController> get categoryEntries =>
      List.unmodifiable(_categoryEntries);
  TextEditingController get categoryEditor =>
      _editingCategory ?? pendingCategory;

  bool get categoriesChanged {
    if (pendingCategory.text.trim().isNotEmpty ||
        _categoryEntries.length != _initialCategories.length) {
      return true;
    }
    for (var i = 0; i < _categoryEntries.length; i++) {
      if (_categoryEntries[i].text != _initialCategories[i]) return true;
    }
    return false;
  }

  bool get urlChanged => urlInput.text != (_initialUrl ?? '');
  bool get geoChanged =>
      latitudeInput.text != _coordinateText(_initialGeo?.latitude) ||
      longitudeInput.text != _coordinateText(_initialGeo?.longitude);
  bool get hasChanges => categoriesChanged || urlChanged || geoChanged;
  bool get hasValues =>
      _categoryEntries.isNotEmpty ||
      pendingCategory.text.trim().isNotEmpty ||
      urlInput.text.trim().isNotEmpty ||
      latitudeInput.text.trim().isNotEmpty ||
      longitudeInput.text.trim().isNotEmpty;

  List<String> get categories {
    if (!categoriesChanged) return List.unmodifiable(_initialCategories);
    final seen = <String>{};
    final result = <String>[];
    for (final entry in _categoryEntries.followedBy([pendingCategory])) {
      final text = entry.text.trim();
      if (text.isNotEmpty && seen.add(text.toLowerCase())) {
        result.add(text);
      }
    }
    return result;
  }

  String? get url {
    if (!urlChanged) return _initialUrl;
    final value = urlInput.text.trim();
    return value.isEmpty ? null : value;
  }

  bool get coordinatesValid =>
      !geoChanged ||
      (latitudeInput.text.trim().isEmpty &&
          longitudeInput.text.trim().isEmpty) ||
      (_coordinate(latitudeInput.text, CalendarGeo.isValidLatitude) != null &&
          _coordinate(longitudeInput.text, CalendarGeo.isValidLongitude) !=
              null);

  bool get showCoordinateError => _validationRequested && !coordinatesValid;

  FocusNode? get coordinateErrorFocus {
    if (coordinatesValid) return null;
    if (_coordinate(latitudeInput.text, CalendarGeo.isValidLatitude) == null) {
      return latitudeFocus;
    }
    return longitudeFocus;
  }

  CalendarGeo? get geo {
    if (!geoChanged) return _initialGeo;
    if (!coordinatesValid) {
      throw StateError('Validate coordinate input before reading the draft.');
    }
    if (latitudeInput.text.trim().isEmpty &&
        longitudeInput.text.trim().isEmpty) {
      return null;
    }
    return CalendarGeo(
      latitude: _coordinate(latitudeInput.text, CalendarGeo.isValidLatitude)!,
      longitude: _coordinate(
        longitudeInput.text,
        CalendarGeo.isValidLongitude,
      )!,
    );
  }

  bool validate() {
    _validationRequested = true;
    notifyListeners();
    final focus = coordinateErrorFocus;
    focus?.requestFocus();
    return focus == null;
  }

  CalendarIcsMeta? applyTo(CalendarIcsMeta? base) {
    if (!coordinatesValid) {
      throw StateError('Validate metadata before saving the draft.');
    }
    if (!hasChanges) return base;
    if (base == null) {
      final values = categories;
      final link = url;
      final coordinates = geo;
      if (values.isEmpty && link == null && coordinates == null) return null;
      return CalendarIcsMeta(categories: values, url: link, geo: coordinates);
    }
    return base.copyWith(
      categories: categoriesChanged ? categories : base.categories,
      url: urlChanged ? url : base.url,
      geo: geoChanged ? geo : base.geo,
    );
  }

  void editCategory(TextEditingController entry) {
    if (!_categoryEntries.contains(entry)) return;
    _editingCategory = entry;
    notifyListeners();
  }

  void finishCategoryEntry() {
    if (_editingCategory != null) {
      _editingCategory = null;
      notifyListeners();
      return;
    }
    final text = pendingCategory.text.trim();
    if (text.isNotEmpty &&
        !_categoryEntries.any(
          (entry) => entry.text.trim().toLowerCase() == text.toLowerCase(),
        )) {
      _categoryEntries.add(
        TextEditingController(text: text)..addListener(notifyListeners),
      );
    }
    pendingCategory.clear();
    notifyListeners();
  }

  void removeCategory(TextEditingController entry) {
    if (!_categoryEntries.remove(entry)) return;
    if (_editingCategory == entry) _editingCategory = null;
    entry.dispose();
    notifyListeners();
  }

  void clearCoordinates() {
    latitudeInput.clear();
    longitudeInput.clear();
  }

  void reset({
    List<String> categories = const [],
    String? url,
    CalendarGeo? geo,
  }) {
    for (final input in [
      pendingCategory,
      urlInput,
      latitudeInput,
      longitudeInput,
    ]) {
      input.removeListener(notifyListeners);
    }
    for (final entry in _categoryEntries) {
      entry.dispose();
    }
    _initialCategories = List.of(categories);
    _initialUrl = url;
    _initialGeo = geo;
    _editingCategory = null;
    _validationRequested = false;
    _categoryEntries
      ..clear()
      ..addAll([
        for (final category in categories)
          TextEditingController(text: category)..addListener(notifyListeners),
      ]);
    pendingCategory.clear();
    urlInput.text = url ?? '';
    latitudeInput.text = _coordinateText(geo?.latitude);
    longitudeInput.text = _coordinateText(geo?.longitude);
    for (final input in [
      pendingCategory,
      urlInput,
      latitudeInput,
      longitudeInput,
    ]) {
      input.addListener(notifyListeners);
    }
    notifyListeners();
  }

  static String _coordinateText(double? value) =>
      value == null ? '' : value.toString();

  static double? _coordinate(String text, bool Function(double) isValid) {
    final value = double.tryParse(text.trim());
    return value != null && isValid(value) ? value : null;
  }

  @override
  void dispose() {
    for (final input in [
      ..._categoryEntries,
      pendingCategory,
      urlInput,
      latitudeInput,
      longitudeInput,
    ]) {
      input.dispose();
    }
    latitudeFocus.dispose();
    longitudeFocus.dispose();
    super.dispose();
  }
}
