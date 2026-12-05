import 'package:flutter/material.dart';

Future<DateTime?> pickDateOfBirth(
  BuildContext context, {
  required DateTime today,
  DateTime? current,
}) => showDatePicker(
  context: context,
  helpText: 'Date of birth',
  firstDate: DateTime(1),
  lastDate: today,
  currentDate: today,
  initialDate: current != null && !current.isAfter(today) ? current : today,
  initialDatePickerMode: DatePickerMode.year,
);
