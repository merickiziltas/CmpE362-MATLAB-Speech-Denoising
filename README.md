# 🎙️ CmpE 362 - Speech Denoising in MATLAB

![MATLAB](https://img.shields.io/badge/MATLAB-R2026b-0076A8?style=for-the-badge)
![Course](https://img.shields.io/badge/Course-CmpE_362-124473?style=for-the-badge)
![Topic](https://img.shields.io/badge/DSP-Speech_Denoising-008675?style=for-the-badge)
![Audio](https://img.shields.io/badge/Audio-16_kHz_PCM-e57622?style=for-the-badge)

## 📌 Executive Summary

How much noise can a filter remove before it starts to damage speech? This **Boğaziçi University CmpE 362** project compares three approaches on five noisy versions of the same 4.57-second recording. Spectral subtraction improved level-matched SNR by **3.96 dB** for white noise. For impulsive noise, a selective median filter changed just **68 of 73,142 samples** to target audible clicks.

[Project brief](docs/Project-Brief.pdf) · [Technical report](docs/CMPE362_Project_Report.pdf) · [Clean reference](results/listening/reference_clean.wav)

![Waveforms before and after filtering white noise and impulsive noise](images/before_after.png)

## 🎧 Listen and Compare

Each comparison WAV plays the **noisy input → FIR → median → STFT**, with half a second of silence between clips. The previews use a common RMS level. The exported signals retain their processing levels.

| Noise | Comparison | Export | Matched SNR in | Matched SNR out | Gain |
| --- | --- | --- | ---: | ---: | ---: |
| White | [Listen](results/listening/compare_white.wav) | [STFT](results/audio/denoised_white.wav) | 3.78 dB | 7.74 dB | +3.96 dB |
| Pink | [Listen](results/listening/compare_pink.wav) | [STFT](results/audio/denoised_pink.wav) | 3.76 dB | 6.03 dB | +2.27 dB |
| Impulsive | [Listen](results/listening/compare_impulsive.wav) | [Median](results/audio/denoised_impulsive.wav) | 8.60 dB | 8.70 dB | +0.10 dB |
| Babble | [Listen](results/listening/compare_babble.wav) | [STFT](results/audio/denoised_babble.wav) | 6.57 dB | 6.84 dB | +0.27 dB |
| Street | [Listen](results/listening/compare_street.wav) | [STFT](results/audio/denoised_street.wav) | 6.58 dB | 6.85 dB | +0.27 dB |

## 🛠️ Signal Processing Methods

- **Band-pass filtering** — An order-320 Hamming FIR passes 80–3,800 Hz. Forward and reverse filtering keeps the output aligned with the reference. The [filter comparison](results/fir_comparison.csv) also tests a shorter FIR, a wider passband and an eighth-order Butterworth IIR.
- **Selective median filtering** — A sample is replaced by its three-point median only if its deviation exceeds both 0.18 and 4.5 times the surrounding mean step. This leaves ordinary speech peaks largely intact.
- **STFT spectral subtraction** — A 25 ms Hann window advances by 10 ms. The quietest 20% of frames provide a noise power estimate for each frequency bin.

## 📊 Why Level Matching Matters

Between 26.5% and 39.7% of the noisy samples reach the PCM limits. The input recordings are also louder than the reference. To separate level differences from waveform error, the evaluation fits one scalar gain per signal before scoring. The [full results](results/snr.csv) include raw and level-matched scores.

STFT scored 8.82 dB on impulsive noise, slightly above the median filter at 8.70 dB. Short clicks remained audible after STFT, so the exported recording uses the selective median filter. The [spectrograms](images/spectrograms.png) and [input spectra](images/input_signals.png) show how the noise differs across recordings.

## 📂 Repository Structure

```text
CmpE362-MATLAB-Speech-Denoising/
├── run_project.m
├── real_speech_noise_dataset_with_noise_alternative_5dB.zip
├── docs/
│   ├── Project-Brief.pdf
│   ├── CMPE362_Project_Report.pdf
│   └── main.tex
├── images/                 # Waveforms, FFT magnitudes and spectrograms
├── results/
│   ├── audio/              # Five denoised WAV files
│   ├── listening/          # Reference and four-way comparisons
│   ├── fir_comparison.csv
│   └── snr.csv
└── README.md
```

## 🚀 How to Run

Open the repository root in MATLAB with **Signal Processing Toolbox** installed. Tested with MATLAB R2026b.

```matlab
run_project('real_speech_noise_dataset_with_noise_alternative_5dB.zip')
```

The script extracts the archive into a temporary directory and regenerates the files in `images/` and `results/`. The supplied dataset names the clean reference `noisy_speech.wav`. All six inputs are mono 16-bit PCM at 16 kHz.

To rebuild the report, run `pdflatex docs/main.tex` from the repository root so LaTeX can resolve the figure paths.

---

## 👨‍💻 Author

**Ahmet Meriç Kızıltaş**  
Department of Computer Engineering, Boğaziçi University
