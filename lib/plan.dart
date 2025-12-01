import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:open_file/open_file.dart';
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

class LamsatdawaScreen extends StatefulWidget {
  const LamsatdawaScreen({super.key});

  @override
  State<LamsatdawaScreen> createState() => _LamsatdawaScreenState();
}

class _LamsatdawaScreenState extends State<LamsatdawaScreen> {
  final uuid = const Uuid();

  bool isFirestoreSaving = false;
  bool isExcelSaving = false;
  bool isStopped = false;

  double excelProgress = 0.0;
  double firestoreProgress = 0.0;

  final TextEditingController countController = TextEditingController();

  @override
  void dispose() {
    countController.dispose();
    super.dispose();
  }

  // ---------------------------
  // توليد معرفات UUID (12 حرف)
  // ---------------------------
  List<String> generateIds(int count) {
    return List.generate(
      count,
          (_) => uuid.v4().replaceAll('-', '').substring(0, 12),
    );
  }

  // ---------------------------
  // حفظ إلى Firestore باستخدام Batches (أسرع)
  // ---------------------------
  Future<void> saveToFirestore(List<String> ids) async {
    if (ids.isEmpty || isStopped) return;

    setState(() => isFirestoreSaving = true);

    final collection =
    FirebaseFirestore.instance.collection('afghanioilds');

    const int maxBatchSize = 450; // أقل من 500 للاحتياط
    int processed = 0;

    while (processed < ids.length && !isStopped) {
      final batch = FirebaseFirestore.instance.batch();

      final int remaining = ids.length - processed;
      final int currentBatchSize =
      remaining > maxBatchSize ? maxBatchSize : remaining;

      for (int i = 0; i < currentBatchSize; i++) {
        if (isStopped) break;

        final id = ids[processed + i];
        final docRef = collection.doc(id);

        batch.set(docRef, {
          'id': id,
          'timestamp': FieldValue.serverTimestamp(),
        });

        firestoreProgress = (processed + i + 1) / ids.length;
      }

      setState(() {}); // تحديث الـ UI

      await batch.commit();
      processed += currentBatchSize;
    }

    setState(() => isFirestoreSaving = false);
  }

  // ---------------------------
  // إنشاء وحفظ ملف Excel باستخدام flutter_file_dialog + params
  // ---------------------------
  Future<void> saveToExcel(List<String> ids) async {
    if (isStopped || ids.isEmpty) return;

    setState(() => isExcelSaving = true);

    final workbook = xlsio.Workbook();
    final sheet = workbook.worksheets[0];

    // العناوين
    sheet.getRangeByName('A1').setText('ID');
    sheet.getRangeByName('B1').setText('Timestamp');

    for (int i = 0; i < ids.length; i++) {
      if (isStopped) break;

      final rowIndex = i + 2;
      sheet.getRangeByIndex(rowIndex, 1).setText(ids[i]);
      sheet
          .getRangeByIndex(rowIndex, 2)
          .setText(DateTime.now().toIso8601String());

      excelProgress = (i + 1) / ids.length;
      setState(() {});
    }

    final List<int> bytes = workbook.saveAsStream();
    workbook.dispose();

    final Uint8List data = Uint8List.fromList(bytes);

    final String fileName =
        'generated_ids_${DateTime.now().millisecondsSinceEpoch}_afghanioilds.xlsx';

    // 👈 هنا تعريف الـ params بشكل صحيح
    final params = SaveFileDialogParams(
      fileName: fileName,
      data: data,
      mimeTypesFilter: const [
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ],
    );

    try {
      // 👈 وهنا استعمالها بالطريقة الصحيحة: params: params
      final String? savedPath =
      await FlutterFileDialog.saveFile(params: params);

      setState(() => isExcelSaving = false);

      if (savedPath != null) {
        await OpenFile.open(savedPath);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('لم يتم اختيار مسار للحفظ')),
          );
        }
      }
    } catch (e) {
      setState(() => isExcelSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل حفظ الملف: $e')),
        );
      }
    }
  }

  // ---------------------------
  // عملية كاملة: توليد + Firestore + Excel
  // ---------------------------
  Future<void> handleGenerateAndSave() async {
    final int count = int.tryParse(countController.text) ?? 0;

    if (count <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال رقم صحيح أكبر من صفر')),
      );
      return;
    }

    setState(() {
      isStopped = false;
      excelProgress = 0.0;
      firestoreProgress = 0.0;
    });

    final ids = generateIds(count);

    await saveToFirestore(ids);

    if (!isStopped) {
      await saveToExcel(ids);
    }

    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        final String message = isStopped
            ? 'تم إيقاف العملية قبل الاكتمال.'
            : 'تم حفظ $count معرف في Firestore وإنشاء ملف Excel بنجاح.';

        return AlertDialog(
          title: Text(isStopped ? 'تم الإيقاف' : 'تمت العملية بنجاح'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('موافق'),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------
  // إيقاف العملية
  // ---------------------------
  void stopProcess() {
    setState(() {
      isStopped = true;
      isExcelSaving = false;
      isFirestoreSaving = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم إيقاف العملية')),
    );
  }

  // ---------------------------
  // واجهة المستخدم
  // ---------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('الزيت الأفغاني'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Center(
          child: Column(
            children: [
              Image.network(
                'https://afghanioil.com/cdn/shop/files/325168988_547710190630949_2238189094490287597_n__1_-removebg-preview.png?v=1712944413&width=300',
                height: 200,
                width: 200,
                fit: BoxFit.cover,
              ),
              const SizedBox(height: 20),
              const Text(
                'الزيت الأفغاني - توليد الأكواد',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'أدخل عدد المعرفات التي تريد توليدها،\nوسيتم حفظها في Firestore وإنشاء ملف Excel لها.',
                style: TextStyle(fontSize: 14, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: countController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'أدخل عدد المعرفات',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed:
                (isExcelSaving || isFirestoreSaving) ? null : handleGenerateAndSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  minimumSize: const Size(double.infinity, 48),
                ),
                child: const Text(
                  'توليد وحفظ المعرفات',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              const SizedBox(height: 16),
              if (isFirestoreSaving || isExcelSaving)
                ElevatedButton(
                  onPressed: stopProcess,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  child: const Text(
                    'إيقاف العملية',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              const SizedBox(height: 16),
              if (isFirestoreSaving)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('جاري رفع البيانات إلى Firestore...'),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: firestoreProgress),
                    const SizedBox(height: 4),
                    Text(
                      '${(firestoreProgress * 100).toStringAsFixed(1)}%',
                      textAlign: TextAlign.left,
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              if (isExcelSaving)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('جاري إنشاء ملف Excel...'),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: excelProgress),
                    const SizedBox(height: 4),
                    Text(
                      '${(excelProgress * 100).toStringAsFixed(1)}%',
                      textAlign: TextAlign.left,
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
