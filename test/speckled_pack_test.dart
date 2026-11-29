import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:storylingo/features/content/data/content_repository.dart';
import 'package:storylingo/features/content/domain/book_manifest.dart';
import 'package:storylingo/features/content/domain/chapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BookManifest manifest;
  late Map<String, Chapter> chapters;

  setUpAll(() async {
    final repository = ContentRepository();
    manifest = await repository.loadManifest(
      'assets/content/speckled-band-b1/manifest.json',
    );
    chapters = {
      for (final summary in manifest.chapters)
        summary.id: await repository.loadChapter(
          manifest: manifest,
          chapterId: summary.id,
        ),
    };
  });

  test('the bundle ships the three starters without duplicates', () async {
    final manifests = await ContentRepository().loadEmbeddedManifests();

    expect(manifests.map((manifest) => manifest.id), [
      'sleepy-hollow-a2',
      'speckled-band-b1',
      'frankenstein-b2',
    ]);
    expect(manifests.map((manifest) => manifest.level.shortLabel), [
      'A2',
      'B1',
      'B2',
    ]);
  });

  test('manifest describes the complete B1 book', () {
    expect(manifest.schemaVersion, 1);
    expect(manifest.packVersion, '1.0.0');
    expect(manifest.id, 'speckled-band-b1');
    expect(manifest.title, 'The Speckled Band');
    expect(manifest.titleFr, 'La Bande mouchetée');
    expect(manifest.author, 'Arthur Conan Doyle');
    expect(manifest.level.id, 'b1');
    expect(manifest.descriptionFr.trim(), isNotEmpty);
    expect(manifest.genres, ['mystery', 'adventure']);
    expect(manifest.isFree, isTrue);
    expect(manifest.chapters, hasLength(3));
    expect(manifest.totalEstimatedMinutes, 18);
    expect(manifest.totalNewWords, 36);

    expect(manifest.chapters.map((chapter) => chapter.id), [
      'chapter-01',
      'chapter-02',
      'chapter-03',
    ]);
    expect(manifest.chapters.map((chapter) => chapter.title), [
      'A Frightened Visitor',
      'The Room with No Reason',
      'The Speckled Band',
    ]);

    for (final (index, summary) in manifest.chapters.indexed) {
      expect(summary.number, index + 1);
      expect(summary.estimatedMinutes, inInclusiveRange(5, 8));
      expect(summary.newWordCount, inInclusiveRange(8, 12));
      final chapter = chapters[summary.id]!;
      expect(summary.id, chapter.id);
      expect(summary.number, chapter.number);
      expect(summary.newWordCount, chapter.vocabulary.length);
    }
  });

  test('every chapter respects the editorial constraints', () {
    for (final summary in manifest.chapters) {
      final chapter = chapters[summary.id]!;
      expect(chapter.bookId, manifest.id);
      expect(chapter.level, manifest.level);
      expect(
        chapter.paragraphs.length,
        inInclusiveRange(4, 6),
        reason: chapter.id,
      );
      expect(chapter.wordCount, inInclusiveRange(350, 450), reason: chapter.id);

      for (final paragraph in chapter.paragraphs) {
        expect(paragraph.segments, isNotEmpty, reason: chapter.id);
        for (final segment in paragraph.segments) {
          expect(segment.text.trim(), isNotEmpty, reason: chapter.id);
        }
      }
    }
  });

  test('audio timings stay aligned with every chapter text', () {
    for (final summary in manifest.chapters) {
      final chapter = chapters[summary.id]!;
      expect(chapter.schemaVersion, 2);
      expect(chapter.hasAudio, isTrue, reason: chapter.id);

      final audio = chapter.audio!;
      expect(audio.voice, 'en-US-AriaNeural');
      expect(
        audio.asset,
        'assets/content/speckled-band-b1/audio/${chapter.id}.mp3',
      );
      expect(File(audio.asset!).existsSync(), isTrue);
      expect(audio.durationMs, inInclusiveRange(120000, 150000));
      expect(audio.words, hasLength(chapter.layout.words.length));
      expect(audio.words.length, greaterThan(300));

      for (final (index, timing) in audio.words.indexed) {
        expect(timing.text, chapter.layout.words[index].text);
        expect(timing.endMs, greaterThan(timing.startMs));
      }
    }
  });

  test('vocabulary is complete, unique and fully referenced', () {
    final bookIds = <String>{};

    for (final summary in manifest.chapters) {
      final chapter = chapters[summary.id]!;
      expect(
        chapter.vocabulary.length,
        inInclusiveRange(8, 12),
        reason: chapter.id,
      );

      final ids = chapter.vocabulary.map((entry) => entry.id).toSet();
      expect(ids, hasLength(chapter.vocabulary.length));
      expect(
        bookIds.intersection(ids),
        isEmpty,
        reason: 'Duplicate vocabulary ids in ${chapter.id}',
      );
      bookIds.addAll(ids);

      final referenced = <String>{};
      for (final paragraph in chapter.paragraphs) {
        for (final segment in paragraph.segments) {
          final vocabId = segment.vocabId;
          if (vocabId == null) continue;
          expect(
            chapter.vocabularyById(vocabId),
            isNotNull,
            reason: '${chapter.id}/$vocabId',
          );
          referenced.add(vocabId);
        }
      }
      expect(referenced, ids, reason: chapter.id);

      final levels = <String, int>{};
      for (final entry in chapter.vocabulary) {
        expect(entry.word.trim(), isNotEmpty);
        expect(entry.partOfSpeech.trim(), isNotEmpty);
        expect(entry.phonetic, contains('/'));
        expect(entry.definitionEn.trim(), isNotEmpty);
        expect(entry.translationFr.trim(), isNotEmpty);
        expect(entry.example.trim(), isNotEmpty);
        expect(entry.cefr, isNotNull, reason: '${chapter.id}/${entry.id}');
        levels.update(entry.cefr!.id, (count) => count + 1, ifAbsent: () => 1);
      }
      expect(
        levels['b1']!,
        greaterThanOrEqualTo(chapter.vocabulary.length ~/ 2),
        reason: chapter.id,
      );
    }

    expect(bookIds, hasLength(36));
  });
}
