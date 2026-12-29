function run_project(zipFile)
%RUN_PROJECT CMPE 362 Speech Noise Removal Project.
%   Author: Ahmet Meric Kiziltas (2022400225)
%   RUN_PROJECT uses the dataset ZIP in the parent or project folder.
%   RUN_PROJECT(ZIPFILE) uses the selected copy of the dataset ZIP.
%   MATLAB and Signal Processing Toolbox are required.

projectFolder = fileparts(mfilename('fullpath'));
if nargin < 1
    zipName = 'real_speech_noise_dataset_with_noise_alternative_5dB.zip';
    zipFile = fullfile(fileparts(projectFolder), zipName);
    if ~isfile(zipFile)
        zipFile = fullfile(projectFolder, zipName);
    end
end
assert(isfile(zipFile), 'The dataset ZIP was not found. Pass its path to run_project.');

dataFolder = tempname;
mkdir(dataFolder);
dataCleanup = onCleanup(@() rmdir(dataFolder, 's')); %#ok<NASGU>
unzip(zipFile, dataFolder);
plotFolder = fullfile(projectFolder, 'images');
resultFolder = fullfile(projectFolder, 'results');
audioFolder = fullfile(resultFolder, 'audio');
for folder = {plotFolder, resultFolder, audioFolder}
    if ~isfolder(folder{1})
        mkdir(folder{1});
    end
end

noiseNames = ["White"; "Pink"; "Impulsive"; "Babble"; "Street"];
noiseTags = lower(noiseNames);
methodNames = ["FIR"; "Median"; "STFT"];
[reference, fs] = read_mono_pcm(fullfile(dataFolder, 'noisy_speech.wav'));
assert(fs == 16000, 'The reference sample rate must be 16 kHz.');
refRMS = sqrt(mean(reference.^2));

count = numel(noiseNames);
N = numel(reference);
noisy = zeros(N, count);
filtered = zeros(N, count, numel(methodNames));
clickMasks = false(N, count);
snrIn = zeros(count, 1);
snrOut = zeros(count, numel(methodNames));
matchedIn = zeros(count, 1);
matchedOut = zeros(count, numel(methodNames));
clippedPct = zeros(count, 1);
pulseCount = zeros(count, 1);

designNames = [ ...
    "FIR, order 80, 80-3800 Hz"; ...
    "FIR, order 320, 80-3800 Hz"; ...
    "FIR, order 320, 80-5000 Hz"; ...
    "Butterworth IIR (order 8), 80-3800 Hz"];
% butter(4, ..., 'bandpass') produces an 8th-order band-pass IIR filter.
[bIIR, aIIR] = butter(4, [80, 3800] / (fs / 2), 'bandpass');
designs = { ...
    {make_fir(80, 80, 3800, fs), 1}, ...
    {make_fir(320, 80, 3800, fs), 1}, ...
    {make_fir(320, 80, 5000, fs), 1}, ...
    {bIIR, aIIR}};
designRawSNR = zeros(count, numel(designs));
designMatchedSNR = zeros(count, numel(designs));
referenceFit = zeros(numel(designs), 1);

for trial = 1:numel(designs)
    coeff = designs{trial};
    referenceFit(trial) = signal_snr(reference, filtfilt(coeff{1}, coeff{2}, reference));
end

for index = 1:count
    dataPath = fullfile(dataFolder, 'noisy_' + noiseTags(index) + '_5dB.wav');
    [x, rate] = read_mono_pcm(dataPath);
    assert(rate == fs && numel(x) == N, 'The WAV file must match the reference sample rate and length.');
    noisy(:, index) = x;
    snrIn(index) = signal_snr(reference, x);
    matchedIn(index) = matched_snr(reference, x);
    clippedPct(index) = 100 * mean(x == -1 | x == 1 - 2^-15);

    for trial = 1:numel(designs)
        coeff = designs{trial};
        bandResult = wav_range(filtfilt(coeff{1}, coeff{2}, x));
        designRawSNR(index, trial) = signal_snr(reference, bandResult);
        designMatchedSNR(index, trial) = matched_snr(reference, bandResult);
        if trial == 2
            filtered(:, index, 1) = bandResult;
        end
    end

    [medianResult, pulseCount(index), clickMasks(:, index)] = suppress_clicks(x);
    filtered(:, index, 2) = wav_range(medianResult);
    filtered(:, index, 3) = wav_range(spectral_subtract(x));

    for method = 1:numel(methodNames)
        y = filtered(:, index, method);
        snrOut(index, method) = signal_snr(reference, y);
        matchedOut(index, method) = matched_snr(reference, y);
    end
end

% Export STFT for continuous noise and the click-targeted median filter for
% impulsive noise, where STFT leaves short high-energy clicks audible.
[~, choice] = max(matchedOut, [], 2);
choice(noiseTags == "impulsive") = 2;

best = zeros(N, count);
rmsRatio = zeros(count, 1);
selectedMatched = zeros(count, 1);
for index = 1:count
    best(:, index) = filtered(:, index, choice(index));
    rmsRatio(index) = sqrt(mean(best(:, index).^2)) / refRMS;
    selectedMatched(index) = matchedOut(index, choice(index));
    destination = fullfile(audioFolder, 'denoised_' + noiseTags(index) + '.wav');
    audiowrite(destination, best(:, index), fs, 'BitsPerSample', 16);
end

summary = table(noiseNames, clippedPct, ...
    snrIn, snrOut(:, 1), snrOut(:, 2), snrOut(:, 3), ...
    matchedIn, matchedOut(:, 1), matchedOut(:, 2), matchedOut(:, 3), ...
    methodNames(choice), selectedMatched - matchedIn, rmsRatio, pulseCount, ...
    'VariableNames', {'Noise','ClippedPct', ...
    'RawInput','RawFIR','RawMedian','RawSTFT', ...
    'MatchedInput','MatchedFIR','MatchedMedian','MatchedSTFT', ...
    'Exported','MatchedChange','OutputRMSRatio','MedianSamplesChanged'});
firSummary = table(designNames, ...
    mean(designRawSNR - snrIn, 1).', ...
    mean(designMatchedSNR - matchedIn, 1).', ...
    designMatchedSNR(1, :).', ...
    designMatchedSNR(2, :).', ...
    referenceFit, ...
    'VariableNames', {'Design','MeanRawChange','MeanMatchedChange', ...
    'WhiteMatched','PinkMatched','ReferenceSNR'});

writetable(summary, fullfile(resultFolder, 'snr.csv'));
writetable(firSummary, fullfile(resultFolder, 'fir_comparison.csv'));
disp(summary);
disp(firSummary);
fprintf('ZIP reference: noisy_speech.wav, %d samples at %d Hz.\n', N, fs);

plot_inputs(reference, noisy, noiseNames, fs, plotFolder);
examples = [1, 3];
plot_waveforms(reference, noisy, best, clickMasks, noiseNames, methodNames(choice), examples, fs, plotFolder);
plot_spectrograms(reference, noisy, best, noiseNames, methodNames(choice), examples, fs, plotFolder);
write_listening_examples(reference, noisy, filtered, noiseTags, fs, resultFolder);
end


function [x, fs] = read_mono_pcm(path)
info = audioinfo(path);
assert(info.NumChannels == 1 && info.BitsPerSample == 16, 'Expected a mono, 16-bit WAV file.');
[x, fs] = audioread(path);
end


function snrValue = signal_snr(reference, test)
snrValue = 10 * log10(sum(reference.^2) / sum((test - reference).^2));
end


function value = matched_snr(reference, test)
% Fit a single scalar gain only for scoring, not for filtering or export.
fitGain = dot(test, reference) / max(dot(test, test), eps);
value = signal_snr(reference, fitGain * test);
end


function y = wav_range(y)
% Avoid new clipping by applying one uniform gain if needed.
maximum = 1 - 2^-15;
y = y * min(1, maximum / max(max(abs(y)), eps));
end


function b = make_fir(order, lowerCutoff, upperCutoff, fs)
b = fir1(order, [lowerCutoff, upperCutoff] / (fs / 2), 'bandpass', hamming(order + 1));
end


function [y, changed, replace] = suppress_clicks(x)
% An isolated click jumps sharply from the three-sample median while the
% surrounding speech steps stay much smaller.
localMedian = medfilt1(x, 3);
deviation = abs(x - localMedian);
stepSize = [0; abs(diff(x))];
windowCount = movsum(ones(size(x)), 41) - movsum(ones(size(x)), 3);
surroundingStep = (movsum(stepSize, 41) - movsum(stepSize, 3)) ./ windowCount;
replace = deviation > 4.5 * surroundingStep & deviation > 0.18;
y = x;
y(replace) = localMedian(replace);
changed = nnz(replace);
end


function y = spectral_subtract(x)
% Estimate noise power from the quietest 20% of short time frames.
frameSize = 400;
hop = 160;
nFFT = 512;
window = hann(frameSize, 'periodic');
pad = frameSize;
extendedLength = frameSize + hop * ceil((numel(x) + 2*pad - frameSize) / hop);
extended = zeros(extendedLength, 1);
extended(pad + (1:numel(x))) = x;
starts = 1:hop:(extendedLength - frameSize + 1);
samples = (0:frameSize-1).' + starts;
frames = extended(samples);
spectrum = fft(frames .* window, nFFT, 1);
power = abs(spectrum).^2;

frameEnergy = sum(frames.^2, 1);
wholeFrames = find(starts > pad & starts + frameSize - 1 <= pad + numel(x));
[~, lowToHigh] = sort(frameEnergy(wholeFrames));
quiet = wholeFrames(lowToHigh(1:max(1, round(0.20 * numel(wholeFrames)))));
noisePower = mean(power(:, quiet), 2);
localPower = movmean(power, 3, 2);
minimumGain = 0.18;
gain = sqrt(max(minimumGain^2, 1 - 1.4 * noisePower ./ max(localPower, eps)));

timeFrames = real(ifft(spectrum .* gain, [], 1));
weighted = timeFrames(1:frameSize, :) .* window;
reconstructed = zeros(extendedLength, 1);
weight = zeros(extendedLength, 1);
for k = 1:numel(starts)
    indices = samples(:, k);
    reconstructed(indices) = reconstructed(indices) + weighted(:, k);
    weight(indices) = weight(indices) + window.^2;
end
keep = pad + (1:numel(x));
y = reconstructed(keep) ./ weight(keep);
y = y(:);
end


function plot_inputs(reference, noisy, labels, fs, folder)
signals = [reference, noisy];
rows = size(signals, 2);
names = ["Reference"; labels];
t = (0:numel(reference)-1).' / fs;
nFFT = 2^nextpow2(numel(reference));
oneSided = 1:(nFFT/2 + 1);
frequencies = (0:nFFT/2).' * fs / nFFT / 1000;
normalization = max(abs(fft(reference, nFFT)));
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [20, 20, 920, 690]);
grid = tiledlayout(fig, rows, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for k = 1:rows
    ax = nexttile(grid);
    plot(ax, t, signals(:, k), 'Color', [0.12 0.30 0.46], 'LineWidth', 0.45);
    xlim(ax, [0 t(end)]);
    ylim(ax, [-1 1]);
    yticks(ax, [-1 0 1]);
    ylabel(ax, names(k));
    grid_style(ax);
    if k == 1
        title(ax, 'Waveforms');
    end
    if k == rows
        xlabel(ax, 'Time (s)');
    else
        ax.XTickLabel = [];
    end

    ax = nexttile(grid);
    transform = fft(signals(:, k), nFFT);
    magnitude = 20 * log10(max(abs(transform(oneSided)) / normalization, 1e-5));
    plot(ax, frequencies, magnitude, 'Color', [0.65 0.30 0.18], 'LineWidth', 0.55);
    xlim(ax, [0 fs/2000]);
    ylim(ax, [-85 5]);
    yticks(ax, [-80 -40 0]);
    grid_style(ax);
    if k == 1
        title(ax, 'FFT magnitude (dB)');
    end
    if k == rows
        xlabel(ax, 'Frequency (kHz)');
    else
        ax.XTickLabel = [];
    end
end
exportgraphics(fig, fullfile(folder, 'input_signals.png'), 'Resolution', 240);
close(fig);
end


function plot_waveforms(reference, noisy, best, clickMasks, names, selectedMethods, examples, fs, folder)
t = (0:numel(reference)-1).' / fs;
win = round(0.16 * fs);
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [20 20 920 360]);
grid = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for row = 1:numel(examples)
    index = examples(row);
    if index == 3
        clicksInWin = movsum(double(clickMasks(:, index)), win);
        clipFrac = movmean(double(abs(noisy(:, index)) >= 1 - 2^-15), win);
        winRMS = sqrt(movmean(noisy(:, index).^2, win));
        valid = winRMS > 0.10 & winRMS < 0.45 & clipFrac < 0.05;
        [~, center] = max(clicksInWin .* double(valid));
    else
        smoothSpeech = movmean(reference.^2, win);
        [~, center] = max(smoothSpeech);
    end
    span = max(1, center-round(0.080*fs)):min(numel(t), center+round(0.080*fs));
    before = noisy(span, index);
    after = best(span, index);
    limit = 1.05 * max(abs([before; after; reference(span)]));
    for k = 1:2
        ax = nexttile(grid);
        if k == 1
            values = before;
            caption = names(index) + " - before";
        else
            values = after;
            caption = names(index) + " - after (" + selectedMethods(index) + ")";
        end
        plot(ax, t(span), values, 'Color', [0.12 0.30 0.46], 'LineWidth', 0.75);
        title(ax, caption);
        xlim(ax, [t(span(1)), t(span(end))]);
        ylim(ax, [-limit, limit]);
        grid_style(ax);
        if k == 1
            ylabel(ax, 'Amplitude');
        end
        if row == numel(examples)
            xlabel(ax, 'Time (s)');
        end
    end
end
exportgraphics(fig, fullfile(folder, 'before_after.png'), 'Resolution', 240);
close(fig);
end


function plot_spectrograms(reference, noisy, best, names, selectedMethods, examples, fs, folder)
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [20 20 1000 510]);
grid = tiledlayout(fig, 2, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
frame = hann(400, 'periodic');
[cleanS, f, t] = spectrogram(reference, frame, 240, 512, fs);
peak = max(abs(cleanS(:)));
for row = 1:numel(examples)
    index = examples(row);
    noisyS = spectrogram(noisy(:, index), frame, 240, 512, fs);
    afterS = spectrogram(best(:, index), frame, 240, 512, fs);
    traces = {cleanS, noisyS, afterS};
    captions = ["Reference", names(index) + " - before", ...
        names(index) + " - after (" + selectedMethods(index) + ")"];
    for k = 1:numel(traces)
        ax = nexttile(grid);
        levels = 20 * log10(max(abs(traces{k}) / peak, 1e-5));
        imagesc(ax, t, f/1000, levels, [-65 0]);
        axis(ax, 'xy');
        ylim(ax, [0 5]);
        title(ax, captions(k));
        ax.FontSize = 10;
        if k == 1
            ylabel(ax, 'Frequency (kHz)');
        end
        if row == numel(examples)
            xlabel(ax, 'Time (s)');
        end
    end
end
colormap(fig, parula);
bar = colorbar;
bar.Layout.Tile = 'east';
bar.Label.String = 'dB';
exportgraphics(fig, fullfile(folder, 'spectrograms.png'), 'Resolution', 240);
close(fig);
end


function grid_style(ax)
ax.FontSize = 10;
ax.Box = 'off';
ax.GridAlpha = 0.13;
grid(ax, 'on');
end


function write_listening_examples(reference, noisy, filtered, tags, fs, resultFolder)
folder = fullfile(resultFolder, 'listening');
if ~isfolder(folder)
    mkdir(folder);
end
refPreview = wav_range(reference * (0.13 / max(sqrt(mean(reference.^2)), eps)));
audiowrite(fullfile(folder, 'reference_clean.wav'), refPreview, fs, 'BitsPerSample', 16);
silence = zeros(round(0.5 * fs), 1);
for index = 1:numel(tags)
    % The segments are ordered as noisy input, FIR, median, then STFT.
    guesses = reshape(filtered(:, index, :), size(noisy, 1), []);
    clips = [noisy(:, index), guesses];
    clips = clips .* (0.13 ./ max(sqrt(mean(clips.^2, 1)), eps));
    clips = wav_range(clips(:));
    clips = reshape(clips, size(noisy, 1), []);
    preview = [clips(:, 1); silence; clips(:, 2); silence; ...
        clips(:, 3); silence; clips(:, 4)];
    audiowrite(fullfile(folder, 'compare_' + tags(index) + '.wav'), ...
        preview, fs, 'BitsPerSample', 16);
end
end
