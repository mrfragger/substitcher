import 'dart:io';
import 'package:flutter/material.dart';
import '../models/audiobook_metadata.dart';
import '../models/color_palette.dart';
import '../screens/svg_palette_screen.dart';
import '../widgets/side_panel.dart';
import 'package:path/path.dart' as path;

class PlayerControls extends StatelessWidget {
  final AudiobookMetadata audiobook;
  final int currentChapterIndex;
  final Duration currentPosition;
  final Duration totalDuration;
  final bool isPlaying;
  final double playbackSpeed;
  final int fileSize;
  final int averageBitrate;
  final bool shuffleEnabled;
  final String conversionType;
  final List<Chapter> playedChapters;
  final String selectedFont;
  final ColorPalette? currentColorPalette;
  final String currentSubtitleText;
  final double subtitleFontSize;
  final double subtitleLineSpacing;
  final double secondarySubtitleLineSpacing;
  final String secondarySubtitleText;
  final double secondarySubtitleFontSize;
  final String secondarySubtitleFont;
  final ColorPalette? secondaryColorPalette;
  final Duration? sleepDuration;
  final SleepTimerAction sleepTimerAction;
  final ValueChanged<SleepTimerAction> onSetSleepTimerAction;
  final double? sliderHoverPosition;
  final String? hoveredChapterTitle;
  final String defaultFont;
  final String defaultConversionType;
  final String? defaultColorPalette;
  final bool hideChapterTitle;
  final bool hoveringPrevChapter;
  final bool hoveringNextChapter;
  final Function(bool) onPrevChapterHover;
  final Function(bool) onNextChapterHover;
  final Function(BuildContext, String) onEditingMenuSelected;
  final String? surahName;

  /// Marks the timeline, so Capture can record only what is above it.
  final Key? timelineKey;

  final VoidCallback onTogglePlayPause;
  final VoidCallback onPreviousChapter;
  final VoidCallback onNextChapter;
  final int repeatCount;
  final String? selectedLutName;
  final String? rangeRepeatLabel;
  final Function(int) onJumpToChapter;
  final VoidCallback onSkipBackward;
  final VoidCallback onSkipForward;
  final VoidCallback? skipToPreviousSubtitle;
  final VoidCallback? skipToNextSubtitle;
  final VoidCallback onIncreaseSpeed;
  final VoidCallback onDecreaseSpeed;
  final VoidCallback onToggleShuffle;
  final VoidCallback onAddBookmark;
  final VoidCallback onTogglePanel;
  final Function(Duration?) onSetSleepTimer;
  final Function(Duration) onSeekTo;
  final Function(double) onSliderHover;
  final VoidCallback onSliderExit;
  final Function(BuildContext, String) onSettingsMenuSelected;
  final PauseMode pauseMode;
  final Function(PauseMode) onPauseModeChanged;
  final VoidCallback onOpenSubtitleManager;
  final bool isYouTubeStream;
  final String? youtubeTitle;
  final String? youtubeChannelName;
  final int? youtubePlaylistCurrentIndex;
  final int? youtubePlaylistTotal;
  final VoidCallback? onShowSubtitlePreferences;
  final VoidCallback? onDownloadSubtitles;
  final VoidCallback? onShowDownload;
  final VoidCallback? onShowYouTubeDialog;
  final VoidCallback? onCloseYouTube;
  final VoidCallback? onShowAudioStreams;
  final String? currentAudioFormat;
  final double shadowOffset;
  final bool blurShadowEnabled;
  final bool isVideoFile;
  final bool hideTitle;
  final String? videoResolution;
  final double? videoFps;
  final TextSpan Function(String text, {double? fontSize, String? fontFamily, ColorPalette? palette, double? lineSpacing, bool isStroke, bool useShadowColor, bool useBlurShadow}) buildColoredTextSpan;

  const PlayerControls({
    super.key,
    required this.audiobook,
    required this.currentChapterIndex,
    required this.currentPosition,
    required this.totalDuration,
    required this.isPlaying,
    required this.playbackSpeed,
    required this.fileSize,
    required this.averageBitrate,
    required this.shuffleEnabled,
    required this.conversionType,
    required this.playedChapters,
    required this.selectedFont,
    required this.currentColorPalette,
    required this.currentSubtitleText,
    required this.subtitleFontSize,
    required this.subtitleLineSpacing,
    required this.secondarySubtitleLineSpacing,
    required this.secondarySubtitleText,
    required this.secondarySubtitleFontSize,
    required this.secondarySubtitleFont,
    required this.secondaryColorPalette,
    required this.sleepDuration,
    required this.sleepTimerAction,
    required this.onSetSleepTimerAction,
    required this.sliderHoverPosition,
    required this.hoveredChapterTitle,
    required this.onTogglePlayPause,
    required this.onPreviousChapter,
    required this.onNextChapter,
    required this.repeatCount,
    required this.selectedLutName,
    required this.onJumpToChapter,
    required this.onSkipBackward,
    required this.onSkipForward,
    required this.onIncreaseSpeed,
    required this.onDecreaseSpeed,
    required this.onToggleShuffle,
    required this.onAddBookmark,
    required this.onTogglePanel,
    required this.onSetSleepTimer,
    required this.onSeekTo,
    required this.onSliderHover,
    required this.onSliderExit,
    required this.onSettingsMenuSelected,
    required this.pauseMode,
    required this.onPauseModeChanged,
    required this.onOpenSubtitleManager,
    required this.buildColoredTextSpan,
    required this.defaultFont,
    required this.defaultConversionType,
    required this.hideChapterTitle,
    required this.hoveringPrevChapter,
    required this.hoveringNextChapter,
    required this.onPrevChapterHover,
    required this.onNextChapterHover,
    required this.onEditingMenuSelected,
    required this.shadowOffset,
    required this.blurShadowEnabled,
    required this.isVideoFile,
    required this. videoResolution,
    required this.videoFps,
    this.hideTitle = false,
    this.skipToPreviousSubtitle,
    this.skipToNextSubtitle,
    this.isYouTubeStream = false,
    this.youtubeTitle,
    this.youtubeChannelName,
    this.youtubePlaylistCurrentIndex,
    this.youtubePlaylistTotal,
    this.onShowSubtitlePreferences,
    this.onDownloadSubtitles,
    this.onShowDownload,
    this.onShowYouTubeDialog,
    this.onCloseYouTube,
    this.defaultColorPalette,
    this.onShowAudioStreams,
    this.currentAudioFormat,
    this.surahName,
    this.rangeRepeatLabel,
    this.timelineKey,
  });

  @override
  Widget build(BuildContext context) {
    final currentChapter = audiobook.chapters.isEmpty
        ? null
        : audiobook.chapters[currentChapterIndex];

    final fileName = isYouTubeStream
        ? youtubeTitle ?? 'YouTube Audio'
        : path.basename(audiobook.path);

    final chapterRemaining = _getChapterRemainingTime();
    final audiobookRemaining = _getAudiobookRemainingTime();
    final progressPercent = (totalDuration.inMilliseconds > 0
        ? (currentPosition.inMilliseconds / totalDuration.inMilliseconds * 100)
        : 0.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
      if (!hideTitle)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (isYouTubeStream) ...[
                    if (onCloseYouTube != null)
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.red, size: 20),
                        onPressed: onCloseYouTube,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Stop YouTube stream',
                      ),
                    const SizedBox(width: 8),
                    const Icon(Icons.headphones, color: Colors.red, size: 16),
                    const SizedBox(width: 8),
                    if (youtubeChannelName != null) ...[
                      Flexible(
                        child: Text(
                          youtubeChannelName!,
                          style: const TextStyle(color: Colors.red, fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (youtubePlaylistCurrentIndex != null && youtubePlaylistTotal != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          '${youtubePlaylistCurrentIndex! + 1}/$youtubePlaylistTotal',
                          style: const TextStyle(color: Colors.yellow, fontSize: 14),
                        ),
                      ],
                      const Text('  ', style: TextStyle(color: Colors.white70, fontSize: 14)),
                    ],
                  ],
                  Expanded(
                    child: RichText(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                        children: [
                          TextSpan(text: fileName),
                          if (currentChapter != null)
                            TextSpan(
                              text: ' -${_formatChapterRemaining(chapterRemaining)}',
                              style: const TextStyle(color: Colors.white54),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (currentChapter != null)
                Row(
                  children: [
                    Flexible(
                      child: RichText(
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                          children: [
                            TextSpan(
                              text: hideChapterTitle
                                  ? '↳ ${currentChapterIndex + 1}/${audiobook.chapters.length}'
                                  : '↳ ${currentChapterIndex + 1}/${audiobook.chapters.length}: ${currentChapter.title}',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Spacer(),
        if (!isVideoFile && secondarySubtitleText.isNotEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.80,
                ),
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Stack(
                      children: [
                          Transform.translate(
                            offset: Offset(shadowOffset, shadowOffset),
                            child: RichText(
                              textAlign: TextAlign.center,
                              text: buildColoredTextSpan(
                                secondarySubtitleText,
                                fontSize: secondarySubtitleFontSize,
                                fontFamily: secondarySubtitleFont,
                                palette: secondaryColorPalette,
                                lineSpacing: secondarySubtitleLineSpacing,
                                isStroke: true,
                                useShadowColor: true,
                              ),
                            ),
                          ),
                        Transform.translate(
                          offset: Offset(shadowOffset, shadowOffset),
                          child: RichText(
                            textAlign: TextAlign.center,
                            text: buildColoredTextSpan(
                              secondarySubtitleText,
                              fontSize: secondarySubtitleFontSize,
                              fontFamily: secondarySubtitleFont,
                              palette: secondaryColorPalette,
                              lineSpacing: secondarySubtitleLineSpacing,
                              isStroke: false,
                              useShadowColor: true,
                            ),
                          ),
                        ),
                        RichText(
                          textAlign: TextAlign.center,
                          text: buildColoredTextSpan(
                            secondarySubtitleText,
                            fontSize: secondarySubtitleFontSize,
                            fontFamily: secondarySubtitleFont,
                            palette: secondaryColorPalette,
                            lineSpacing: secondarySubtitleLineSpacing,
                            isStroke: false,
                            useBlurShadow: blurShadowEnabled,
                          ),
                        ),
                          RichText(
                            textAlign: TextAlign.center,
                            text: buildColoredTextSpan(
                              secondarySubtitleText,
                              fontSize: secondarySubtitleFontSize,
                              fontFamily: secondarySubtitleFont,
                              palette: secondaryColorPalette,
                              lineSpacing: secondarySubtitleLineSpacing,
                              isStroke: true,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (!isVideoFile) const SizedBox(height: 16),
        if (!isVideoFile && currentSubtitleText.isNotEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.80,
                ),
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Stack(
                      children: [
                        Transform.translate(
                          offset: Offset(shadowOffset, shadowOffset),
                          child: RichText(
                            textAlign: TextAlign.center,
                            text: buildColoredTextSpan(
                              currentSubtitleText,
                              lineSpacing: subtitleLineSpacing,
                              isStroke: true,
                              useShadowColor: true,
                            ),
                          ),
                        ),
                        Transform.translate(
                          offset: Offset(shadowOffset, shadowOffset),
                          child: RichText(
                            textAlign: TextAlign.center,
                            text: buildColoredTextSpan(
                              currentSubtitleText,
                              lineSpacing: subtitleLineSpacing,
                              isStroke: false,
                              useShadowColor: true,
                            ),
                          ),
                        ),
                        RichText(
                          textAlign: TextAlign.center,
                          text: buildColoredTextSpan(
                            currentSubtitleText,
                            lineSpacing: subtitleLineSpacing,
                            isStroke: false,
                            useBlurShadow: blurShadowEnabled,
                          ),
                        ),
                        RichText(
                          textAlign: TextAlign.center,
                          text: buildColoredTextSpan(
                            currentSubtitleText,
                            lineSpacing: subtitleLineSpacing,
                            isStroke: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        const Spacer(),
        Padding(
          key: timelineKey,
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 2),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final sliderWidth = constraints.maxWidth;

                  return Column(
                    children: [
                      MouseRegion(
                        onHover: (event) {
                          final localX = event.localPosition.dx;
                          onSliderHover(localX);
                        },
                        onExit: (_) => onSliderExit(),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            GestureDetector(
                              onTapDown: (details) {
                                final localX = details.localPosition.dx;
                                final clickTime = Duration(
                                  milliseconds: ((localX / sliderWidth) * totalDuration.inMilliseconds).toInt()
                                );
                                onSeekTo(clickTime);
                              },
                              child: SizedBox(
                                height: 32,
                                child: CustomPaint(
                                  painter: ProgressBarPainter(
                                    currentPosition: currentPosition,
                                    totalDuration: totalDuration,
                                    chapters: audiobook.chapters,
                                  ),
                                  size: Size(sliderWidth, 32),
                                ),
                              ),
                            ),
                            if (hoveredChapterTitle != null && sliderHoverPosition != null)
                              Positioned(
                                left: () {
                                  final tooltipWidth = 250.0;
                                  var leftPos = sliderHoverPosition! - (tooltipWidth / 2);
                                  if (leftPos < 0) {
                                    leftPos = 0;
                                  } else if (leftPos + tooltipWidth > sliderWidth) {
                                    leftPos = sliderWidth - tooltipWidth;
                                  }
                                  return leftPos;
                                }(),
                                top: -70,
                                child: Container(
                                  width: 250,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.deepPurple,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _formatDuration(Duration(
                                          milliseconds: ((sliderHoverPosition! / sliderWidth) * totalDuration.inMilliseconds).toInt()
                                        )),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (hoveredChapterTitle!.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          hoveredChapterTitle!,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                          ),
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: RichText(
                        overflow: TextOverflow.ellipsis,
                        text: TextSpan(
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontFamily: 'monospace',
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          children: [
                            TextSpan(
                              text: '${progressPercent.toStringAsFixed(1)}% ',
                              style: const TextStyle(color: Colors.orange),
                            ),
                            TextSpan(text: '${_formatDurationWithMs(currentPosition)} '),
                            TextSpan(
                              text: '${_formatDuration(totalDuration)} ',
                              style: const TextStyle(color: Colors.orange),
                            ),
                            TextSpan(text: selectedFont),
                            TextSpan(text: ' '),
                            TextSpan(
                              text: conversionType,
                              style: const TextStyle(color: Colors.orange),
                            ),
                            if (currentColorPalette != null) ...[
                              TextSpan(text: ' ${currentColorPalette!.name}'),
                            ],
                            TextSpan(text: ' '),
                            TextSpan(
                              text: '${subtitleFontSize.toInt()}',
                              style: const TextStyle(color: Colors.orange),
                            ),
                            TextSpan(text: ' ${subtitleLineSpacing.toStringAsFixed(2)}'),
                            if (surahName != null && surahName!.isNotEmpty) ...[
                              TextSpan(
                                text: '  ',
                              ),
                              TextSpan(
                                text: ' $surahName',
                                style: const TextStyle(
                                  color: Colors.orange,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        if (shuffleEnabled)
                          Text(
                            '${playedChapters.length}/${audiobook.chapters.length} ',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontFamily: 'monospace',
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        RichText(
                          text: TextSpan(
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontFamily: 'monospace',
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                            children: [
                             if (isYouTubeStream && currentAudioFormat != null)
                               TextSpan(text: '$currentAudioFormat • '),
                             if (pauseMode != PauseMode.disabled && pauseMode != PauseMode.dictionary)
                               TextSpan(text: '${_getPauseModeText(pauseMode)} • '),
                            if (videoResolution != null) ...[
                              TextSpan(
                                text: '$videoResolution ',
                                style: const TextStyle(color: Colors.orange),
                              ),
                            ],
                            if (videoFps != null) ...[
                              TextSpan(
                                text: '${videoFps!.toStringAsFixed(0)}fps ',
                              ),
                            ],
                            if (rangeRepeatLabel != null)
                              TextSpan(
                                text: '$rangeRepeatLabel ',
                                style: const TextStyle(color: Colors.white),
                              ),
                            if (selectedLutName != null && selectedLutName!.isNotEmpty)
                              TextSpan(
                                text: '✦ $selectedLutName ',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            if (repeatCount > 1)
                              TextSpan(
                                text: 'Repeat ${repeatCount}x ',
                                style: const TextStyle(color: Colors.white),
                              ),
                              TextSpan(
                                text: '${playbackSpeed.toStringAsFixed(1)}x',
                                style: const TextStyle(color: Colors.orange),
                              ),
                              TextSpan(text: ' ${_formatFileSize(fileSize)}'),
                              if (averageBitrate > 0) ...[
                                TextSpan(text: ' '),
                                TextSpan(
                                  text: '${averageBitrate}kbps',
                                  style: const TextStyle(color: Colors.orange),
                                ),
                              ],
                              TextSpan(text: ' -${_formatDuration(audiobookRemaining)}'),
                              if (blurShadowEnabled)
                                const TextSpan(
                                  text: ' blur',
                                  style: TextStyle(color: Colors.orange),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        _buildControls(context),
        const SizedBox(height: 1),
      ],
    );
  }

  Widget _buildControls(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: onDecreaseSpeed,
          icon: const Icon(Icons.hourglass_bottom),
          color: Colors.white70,
          iconSize: 20,
          tooltip: 'Decrease speed [',
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: onIncreaseSpeed,
          icon: const Icon(Icons.hourglass_top),
          color: Colors.white70,
          iconSize: 20,
          tooltip: 'Increase speed ]',
        ),
        const SizedBox(width: 16),

        PopupMenuButton<String>(
          icon: const Icon(Icons.text_fields, color: Colors.white70, size: 24),
          tooltip: 'Appearance & Subtitles',
          onSelected: (value) => onSettingsMenuSelected(context, value),
          itemBuilder: (context) => [
            const PopupMenuItem<String>(
              enabled: false,
              height: 30,
              child: Text('Font Line Space (^↑/↓)', style: TextStyle(fontSize: 12)),
            ),
            const PopupMenuItem<String>(
              enabled: false,
              height: 30,
              child: Text('Font Size (↑/↓ or Alt⌥+↑/↓)', style: TextStyle(fontSize: 12)),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'editvttshow',
              child: Text('load _vttshow.vtt Edit (TAB)'),
            ),
            const PopupMenuItem(
              value: 'useBlurShadow',
              child: Text('Blur on/off 2x cpu (⇧B)'),
            ),
            const PopupMenuItem(
              value: 'hideChapterTitle',
              child: Text('Chapter Title Hide/Show (⇧H)'),
            ),
            const PopupMenuItem(
              value: 'copyCurrentSubtitle',
              child: Text('Copy Current Subtitle (u / U / ^u)'),
            ),
            const PopupMenuItem(
              value: 'set_default',
              child: Text('Set Font/Color as Default (^t)'),
            ),
            PopupMenuItem(
              value: 'apply_default',
              child: Tooltip(
                message: 'Default: $defaultFont, ${defaultConversionType == 'none' ? 'original' : defaultConversionType}${defaultColorPalette != null ? ', $defaultColorPalette' : ', No Color'}',
                waitDuration: const Duration(milliseconds: 100),
                child: const Text('Apply Font/Color Default (t)'),
              ),
            ),
              const PopupMenuItem(
                value: 'subtitle_manager',
                child: Text('Subtitle Manager (v)'),
              ),
              PopupMenuItem(
                enabled: false,
                child: PopupMenuButton<PauseMode>(
                  child: const Text(
                    'Pause Mode Menu',
                    style: TextStyle(color: Colors.amber),
                  ),
                  onSelected: onPauseModeChanged,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: PauseMode.disabled,
                      child: Row(
                        children: [
                          if (pauseMode == PauseMode.disabled)
                            const Icon(Icons.check, size: 16, color: Colors.amber),
                          if (pauseMode == PauseMode.disabled)
                            const SizedBox(width: 8),
                          const Text(
                            'Disable Pause Mode (g)',
                            style: TextStyle(color: Colors.amber),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: PauseMode.pause2s,
                      child: Row(
                        children: [
                          if (pauseMode == PauseMode.pause2s)
                            const Icon(Icons.check, size: 16, color: Colors.amber),
                          if (pauseMode == PauseMode.pause2s)
                            const SizedBox(width: 8),
                          const Text(
                            'Pause Mode 2s (⇧G)',
                            style: TextStyle(color: Colors.amber),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: PauseMode.pause3s,
                      child: Row(
                        children: [
                          if (pauseMode == PauseMode.pause3s)
                            const Icon(Icons.check, size: 16, color: Colors.amber),
                          if (pauseMode == PauseMode.pause3s)
                            const SizedBox(width: 8),
                          const Text(
                            'Pause Mode 3s',
                            style: TextStyle(color: Colors.amber),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: PauseMode.pause5s,
                      child: Row(
                        children: [
                          if (pauseMode == PauseMode.pause5s)
                            const Icon(Icons.check, size: 16, color: Colors.amber),
                          if (pauseMode == PauseMode.pause5s)
                            const SizedBox(width: 8),
                          const Text(
                            'Pause Mode 5s',
                            style: TextStyle(color: Colors.amber),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: PauseMode.pause10s,
                      child: Row(
                        children: [
                          if (pauseMode == PauseMode.pause10s)
                            const Icon(Icons.check, size: 16, color: Colors.amber),
                          if (pauseMode == PauseMode.pause10s)
                            const SizedBox(width: 8),
                          const Text(
                            'Pause Mode 10s',
                            style: TextStyle(color: Colors.amber),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: PauseMode.dictionary,
                      child: Row(
                        children: [
                          if (pauseMode == PauseMode.dictionary)
                            const Icon(Icons.check, size: 16, color: Colors.amber),
                          if (pauseMode == PauseMode.dictionary)
                            const SizedBox(width: 8),
                          const Text(
                            'Dictionary Mode (d)',
                            style: TextStyle(color: Colors.amber),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
           ],
        ),
        const SizedBox(width: 8),

        if (!isYouTubeStream)
          MouseRegion(
            onEnter: (_) => onPrevChapterHover(true),
            onExit: (_) => onPrevChapterHover(false),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  onPressed: onPreviousChapter,
                  icon: const Icon(Icons.skip_previous),
                  color: Colors.white70,
                  iconSize: 28,
                ),
                if (hoveringPrevChapter && currentChapterIndex > 0)
                  Positioned(
                    bottom: 50,
                    left: -100,
                    child: Container(
                      width: 250,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Prev Chapter (⇧←)',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            audiobook.chapters[currentChapterIndex - 1].title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

        if (!isYouTubeStream)
          const SizedBox(width: 8),

        IconButton(
          onPressed: skipToPreviousSubtitle,
          icon: const Icon(Icons.arrow_back_ios_outlined),
          color: Colors.white70,
          iconSize: 24,
          tooltip: 'Prev Sub ←',
        ),
        const SizedBox(width: 12),
        IconButton(
          onPressed: onTogglePlayPause,
          icon: Icon(isPlaying ? Icons.pause_circle : Icons.play_circle),
          color: Colors.deepPurple,
          iconSize: 28,
        ),
        const SizedBox(width: 12),
        IconButton(
          onPressed: skipToNextSubtitle,
          icon: const Icon(Icons.arrow_forward_ios_outlined),
          color: Colors.white70,
          iconSize: 24,
          tooltip: 'Next Sub →',
        ),

        if (!isYouTubeStream)
          MouseRegion(
            onEnter: (_) => onNextChapterHover(true),
            onExit: (_) => onNextChapterHover(false),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  onPressed: onNextChapter,
                  icon: const Icon(Icons.skip_next),
                  color: Colors.white70,
                  iconSize: 28,
                ),
                if (hoveringNextChapter && currentChapterIndex < audiobook.chapters.length - 1)
                  Positioned(
                    bottom: 50,
                    left: -100,
                    child: Container(
                      width: 250,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Next Chapter (⇧→)',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            audiobook.chapters[currentChapterIndex + 1].title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

        const SizedBox(width: 16),

        if (!isYouTubeStream)
          IconButton(
            onPressed: onToggleShuffle,
            icon: const Icon(Icons.shuffle),
            color: shuffleEnabled ? Colors.deepPurple : Colors.white70,
            iconSize: 24,
            tooltip: shuffleEnabled ? 'Shuffle ${playedChapters.length}/${audiobook.chapters.length}' : 'Shuffle off',
          ),

        if (!isYouTubeStream)
          PopupMenuButton<void>(
            icon: Icon(
              Icons.access_time,
              color: sleepDuration != null
                  ? (sleepTimerAction == SleepTimerAction.closeApp ? Colors.deepPurple : Colors.blue)
                  : (sleepTimerAction == SleepTimerAction.pauseOnly ? Colors.yellow : Colors.white70),
              size: 24,
            ),
            tooltip: sleepTimerAction == SleepTimerAction.pauseOnly
                ? 'Sleep Timer (Pause)'
                : 'Sleep Timer (Close)',
            itemBuilder: (context) => [
              PopupMenuItem<void>(
                enabled: false,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('When done: ', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        onSetSleepTimerAction(SleepTimerAction.pauseOnly);
                        Navigator.pop(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: sleepTimerAction == SleepTimerAction.pauseOnly
                              ? Colors.deepPurple
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.deepPurple),
                        ),
                        child: Text(
                          'Pause',
                          style: TextStyle(
                            color: sleepTimerAction == SleepTimerAction.pauseOnly
                                ? Colors.white
                                : Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () {
                        onSetSleepTimerAction(SleepTimerAction.closeApp);
                        Navigator.pop(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: sleepTimerAction == SleepTimerAction.closeApp
                              ? Colors.deepPurple
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.deepPurple),
                        ),
                        child: Text(
                          'Close App',
                          style: TextStyle(
                            color: sleepTimerAction == SleepTimerAction.closeApp
                                ? Colors.white
                                : Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(seconds: -1)),
                child: const Text('Off (⇧Z)'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(minutes: 15)),
                child: const Text('15 minutes'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(minutes: 30)),
                child: const Text('30 minutes'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(minutes: 45)),
                child: const Text('45 minutes'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(minutes: 60)),
                child: const Text('60 minutes'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(minutes: 90)),
                child: const Text('90 minutes'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(minutes: 120)),
                child: const Text('120 minutes'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(const Duration(minutes: -1)),
                child: const Text('End of Audiobook'),
              ),
              PopupMenuItem<void>(
                onTap: () => onSetSleepTimer(Duration.zero),
                child: const Text('Chapter end (z)'),
              ),
            ],
          ),

        const SizedBox(width: 8),
        if (!isYouTubeStream)
          Tooltip(
            message: 'Add Bookmark (n)',
            child: IconButton(
              onPressed: onAddBookmark,
              icon: const Icon(Icons.bookmark_add),
              iconSize: 24,
            ),
          ),

          if (!isYouTubeStream)
            PopupMenuButton<String>(
              icon: const Icon(Icons.view_timeline),
              iconSize: 28,
              tooltip: 'Chapters (c)',
              onSelected: (value) {
                if (value == 'chapters') {
                  onTogglePanel();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem<String>(
                  enabled: false,
                  height: 40,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const PopupMenuDivider(),
                      Text(
                        'Repeat Count:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '^1 to ^0 (1x-10x)',
                        style: TextStyle(
                          color: Colors.orange,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem<String>(
                  value: 'chapters',
                  child: Row(
                    children: [
                      const Icon(Icons.view_timeline, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        'Show Chapters (c)',
                        style: TextStyle(
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

        const SizedBox(width: 8),

        if (isYouTubeStream) ...[
          if (onShowAudioStreams != null)
            IconButton(
              icon: const Icon(Icons.graphic_eq, color: Colors.white70),
              onPressed: () {
                onShowAudioStreams!();
              },
              iconSize: 24,
              tooltip: 'Audio streams',
            ),
          const SizedBox(width: 8),
          if (onShowSubtitlePreferences != null)
            IconButton(
              icon: const Icon(Icons.closed_caption_outlined, color: Colors.white70),
              onPressed: onShowSubtitlePreferences,
              iconSize: 24,
              tooltip: 'Subtitle preferences',
            ),
          const SizedBox(width: 8),
          if (onDownloadSubtitles != null)
            IconButton(
              icon: const Icon(Icons.subtitles, color: Colors.white70),
              onPressed: onDownloadSubtitles,
              iconSize: 24,
              tooltip: 'Download subtitles (wait 10s)',
            ),
          const SizedBox(width: 8),
          if (onShowDownload != null)
            IconButton(
              icon: const Icon(Icons.download, color: Colors.white70),
              onPressed: onShowDownload,
              iconSize: 24,
              tooltip: 'Download audio (⇧D)',
            ),
          const SizedBox(width: 8),
          if (onShowYouTubeDialog != null)
            IconButton(
              icon: const Icon(Icons.link, color: Colors.white70),
              onPressed: onShowYouTubeDialog,
              iconSize: 24,
              tooltip: 'Change YouTube URL (⇧Y)',
            ),
          const SizedBox(width: 8),
        ],



        if (!isYouTubeStream && !isVideoFile)
        PopupMenuButton<String>(
          icon: const Icon(Icons.compress, color: Colors.white70, size: 24),
          tooltip: 'Slicing',
          onSelected: (value) => onEditingMenuSelected(context, value),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'set_in',
              child: Text('Set In Point (i)'),
            ),
            const PopupMenuItem(
              value: 'set_in_last_out',
              child: Text('Set In Point to Last Out Point (⇧i)'),
            ),
            const PopupMenuItem(
              value: 'set_out',
              child: Text('Set Out Point ( o )'),
            ),
            const PopupMenuItem(
              value: 'seekToSubtitleEnd',
              child: Text('Listen, Seek to End of Sub ( ; )'),
            ),
            const PopupMenuItem(
              value: 'seek_back_1s',
              child: Text('Listen, Backward 1s ( j )'),
            ),
            const PopupMenuItem(
              value: 'seek_forward_1s',
              child: Text('Listen, Forward 1s ( k )'),
            ),
            const PopupMenuItem(
              value: 'replay_back',
              child: Text('Listen, Backward 100ms ( , )'),
            ),
            const PopupMenuItem(
              value: 'replay_forward',
              child: Text('Listen, Forward 100ms ( . )'),
            ),
          ],
        ),
        if (!isYouTubeStream && isVideoFile && !Platform.isAndroid)
          PopupMenuButton<String>(
            icon: const Icon(Icons.movie_edit, color: Colors.white70, size: 24),
            tooltip: 'Video Editing',
            onSelected: (value) => onEditingMenuSelected(context, value),
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'set_in', child: Text('Set In Point ( i )')),
              const PopupMenuItem(value: 'set_out', child: Text('Set Out Point ( o )')),
              const PopupMenuItem(value: 'set_in_last_out', child: Text('Set In Point to Last Out Point ( ⇧i )')),
              const PopupMenuItem(value: 'handleBlurCycle', child: Text('Blur Regions ( - )')),
              const PopupMenuItem(value: 'startDefiningTrackedBlur', child: Text('(Mac) Motion-Tracking Blur ( _ )')),
              const PopupMenuItem(value: 'open_lut_picker', child: Text('LUTs Picker ( ^L )')),
              const PopupMenuItem(value: 'combine_cuts', child: Text('All Cuts Combine → Encode  ( ⇧A )')),
              const PopupMenuItem(value: 'seek_back_1s', child: Text('Back 1s ( j )')),
              const PopupMenuItem(value: 'seek_forward_1s', child: Text('Forward 1s ( k )')),
              const PopupMenuItem(value: 'replay_back', child: Text('Back 1 Frame ( , )')),
              const PopupMenuItem(value: 'replay_forward', child: Text('Forward 1 Frame ( . )')),
            ],
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            icon: const Icon(Icons.image, color: Colors.white70, size: 24),
            tooltip: 'Images',
            onSelected: (value) => onSettingsMenuSelected(context, value),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'openAvifGallery',
                child: Text('avif Gallery (^g)'),
              ),
              const PopupMenuItem(
                value: 'openJoinImages',
                child: Text('Join Images (^G)'),
              ),
              if (SvgPaletteScreen.isSupported)
                const PopupMenuItem(
                  value: 'openSvgPalette',
                  child: Text('Image to Animated SVG (^d)'),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'openImage',
                child: Text('Open Image (^b)'),
              ),
              const PopupMenuItem(
                value: 'pasteImage',
                child: Text('Paste Image (^/⌘+v)'),
              ),
              const PopupMenuItem(
                value: 'prevImage',
                child: Text('Prev Image ( { )'),
              ),
              const PopupMenuItem(
                value: 'nextImage',
                child: Text('Next Image ( } )'),
              ),
              const PopupMenuItem(
                value: 'copyImage',
                child: Text('Copy Image/sub to Clipboard (^/⌘+c)'),
              ),
              const PopupMenuItem(
                value: 'exportImage',
                child: Text('Export Image avif/jpg/png (^⌘+e)'),
              ),
              const PopupMenuItem(
                value: 'open_lut_picker',
                child: Text('LUT Picker (^L)'),
              ),
            ],
          ),
        const SizedBox(width: 8),

        PopupMenuButton<String>(
          icon: const Icon(Icons.settings, color: Colors.white70, size: 24),
          tooltip: 'Settings',
          onSelected: (value) => onSettingsMenuSelected(context, value),
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'adhan_clock',
              child: Text('Adhan Clock (m)'),
            ),
            const PopupMenuItem(
              value: 'fullscreen',
              child: Text('Fullscreen (y)'),
            ),
            if (!isYouTubeStream && !Platform.isAndroid && !Platform.isIOS) ...[
              const PopupMenuItem(
                value: 'youtube_dialog',
                child: Text('YouTube Audio (⇧Y)'),
              ),
              const PopupMenuItem(
                value: 'encoder',
                child: Text('Encode Audiobook (e)'),
              ),
              const PopupMenuItem(
                value: 'copy_metadata',
                child: Text('Copy Metadata (⇧M)'),
              ),
              const PopupMenuItem(
                value: 'copy_chapters',
                child: Text('Copy Chapters List & .txt (⇧R)'),
              ),
              const PopupMenuItem(
                value: 'open_dir',
                child: Text('Open Dir of Audiobook (⌘L)'),
              ),
              const PopupMenuItem(
                value: 'load',
                child: Text('Load Audiobook (l)'),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Duration _getChapterRemainingTime() {
    if (audiobook.chapters.isEmpty) {
      return Duration.zero;
    }

    final chapter = audiobook.chapters[currentChapterIndex];
    final remaining = chapter.endTime - currentPosition;

    return Duration(
      milliseconds: (remaining.inMilliseconds / playbackSpeed).round()
    );
  }

  Duration _getAudiobookRemainingTime() {
    final remaining = totalDuration - currentPosition;
    return Duration(
      milliseconds: (remaining.inMilliseconds / playbackSpeed).round()
    );
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String _formatDurationWithMs(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);
    final ms = d.inMilliseconds.remainder(1000);
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${ms.toString().padLeft(3, '0')}';
  }

  String _formatChapterRemaining(Duration d) {
    const ltrEmbed = '\u202A';
    const popDir = '\u202C';

    if (d.inHours > 0) {
      final hours = d.inHours;
      final minutes = d.inMinutes.remainder(60);
      final seconds = d.inSeconds.remainder(60);
      final timeString = '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
      return '$ltrEmbed$timeString$popDir';
    } else {
      final minutes = d.inMinutes;
      final seconds = d.inSeconds.remainder(60);
      final timeString = '$minutes:${seconds.toString().padLeft(2, '0')}';
      return '$ltrEmbed$timeString$popDir';
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '${bytes}B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).floor()}KiB';
    return '${(bytes / (1024 * 1024)).floor()}MiB';
  }
}

String _getPauseModeText(PauseMode mode) {
  switch (mode) {
    case PauseMode.pause2s:
      return 'Pause 2s';
    case PauseMode.pause3s:
      return 'Pause 3s';
    case PauseMode.pause5s:
      return 'Pause 5s';
    case PauseMode.pause10s:
      return 'Pause 10s';
    case PauseMode.dictionary:
      return 'Dict';
    case PauseMode.disabled:
      return '';
  }
}

class ProgressBarPainter extends CustomPainter {
  final Duration currentPosition;
  final Duration totalDuration;
  final List<Chapter> chapters;

  ProgressBarPainter({
    required this.currentPosition,
    required this.totalDuration,
    this.chapters = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    final totalMillis = totalDuration.inMilliseconds;
    if (totalMillis == 0) return;

    final barHeight = 4.0;
    final yOffset = (size.height - barHeight) / 2;

    final trackPaint = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(0, yOffset, size.width, barHeight),
      trackPaint,
    );

    final progress = (currentPosition.inMilliseconds / totalMillis) * size.width;
    final progressPaint = Paint()
      ..color = Colors.deepPurple
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(0, yOffset, progress, barHeight),
      progressPaint,
    );

    if (chapters.length > 1 && chapters.length <= 400) {
      final markerPaint = Paint()
        ..color = Colors.teal
        ..style = PaintingStyle.fill;
      for (final chapter in chapters) {
        if (chapter.startTime.inMilliseconds <= 0) continue;
        final x = (chapter.startTime.inMilliseconds / totalMillis) * size.width;
        canvas.drawRect(
          Rect.fromLTWH(x - 0.5, yOffset, 1, barHeight),
          markerPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(ProgressBarPainter oldDelegate) {
    return oldDelegate.currentPosition != currentPosition ||
           oldDelegate.totalDuration != totalDuration;
  }
}
