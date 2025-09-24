function outCsv = burst_capture_raw(varargin)
% Minimal burst_capture_raw: generate a sine burst and capture 2 channels to MAT file.

% Defaults
DEFAULT_SAMPLE_RATE      = 2.0e7;
DEFAULT_AMPLITUDE_V      = 0.2;
DEFAULT_BURST_PERIODS    = 5;
DEFAULT_SETTLING_S       = 0.01;
DEFAULT_MEAS_SECONDS     = 0.002;
DEFAULT_PRETRIGGER_RATIO = 0.10;

% Parameters
p = inputParser;
addParameter(p, 'Output', '', @(x)ischar(x) || isstring(x));
addParameter(p, 'Frequency', 40000.0);
addParameter(p, 'Amplitude', DEFAULT_AMPLITUDE_V);
addParameter(p, 'BurstPeriods', DEFAULT_BURST_PERIODS);
addParameter(p, 'SampleRate', DEFAULT_SAMPLE_RATE);
addParameter(p, 'MeasurementSeconds', DEFAULT_MEAS_SECONDS);
addParameter(p, 'SettlingTime', DEFAULT_SETTLING_S);
addParameter(p, 'PreTriggerRatio', DEFAULT_PRETRIGGER_RATIO);
addParameter(p, 'Ch1Range', 8.0);
addParameter(p, 'Ch2Range', 0.5);
addParameter(p, 'Ch1Coupling', 'ac');
addParameter(p, 'Ch2Coupling', 'ac');
parse(p, varargin{:});
args = p.Results;

% Output path
if ~isempty(args.Output)
    outCsv = char(args.Output);
else
    outCsv = 'burst_capture_raw.mat';
end

% Load/Init LibTiePie (no guards)
NET.addAssembly('LibTiePie.dll');
LibTiePie.LibInit();
LibTiePie.Network.set_AutoDetectEnabled(true);
LibTiePie.DeviceList.Update();

% Discover first device with generator and oscilloscope
gen = [];
scp = [];
count = LibTiePie.DeviceList.get_Count();
for i = 0:int32(count-1)
    item = LibTiePie.DeviceList.get_Item(i);
    if item.CanOpen(LibTiePie.DeviceType.Generator) && item.CanOpen(LibTiePie.DeviceType.Oscilloscope)
        gen = item.OpenGenerator();
        scp = item.OpenOscilloscope();
        break;
    end
end

% Generator setup
gen.Stop();
gen.set_OutputOn(false);
pause(0.01);
gen.set_SignalType(LibTiePie.SignalType.Sine);
gen.set_Amplitude(args.Amplitude);
gen.set_Offset(0);
gen.set_Mode(LibTiePie.GeneratorMode.BurstCount);
gen.set_BurstCount(int32(args.BurstPeriods));

% Oscilloscope setup
scp.set_MeasureMode(LibTiePie.MeasureMode.Block);
chCount = min(2, int32(scp.get_Channels().get_Count()));
for ci = 0:int32(chCount-1)
    ch = scp.get_Channels().get_Item(ci);
    ch.set_Enabled(true);
    coup = lower(char(args.Ch1Coupling));
    rngV = args.Ch1Range;
    if ci == 1
        coup = lower(char(args.Ch2Coupling));
        rngV = args.Ch2Range;
    end
    if strcmp(coup, 'dc')
        ch.set_Coupling(LibTiePie.Coupling.DCV);
    else
        ch.set_Coupling(LibTiePie.Coupling.ACV);
    end
    ch.set_Range(rngV);
end

scp.set_SampleRate(args.SampleRate);
actualSR = scp.get_SampleRate();
scp.set_PreSampleRatio(args.PreTriggerRatio);

% Trigger on generator start
trigIn = scp.get_TriggerInputs().GetById(LibTiePie.TriggerInputID.GeneratorStart);
trigIn.set_Enabled(true);

% Enable generator output
gen.set_OutputOn(true);

% Capture once
gen.set_Frequency(args.Frequency);

samples_from_seconds = ceil(args.MeasurementSeconds * actualSR);
total_samples = ceil(samples_from_seconds / (1.0 - args.PreTriggerRatio));
scp.set_RecordLength(int64(total_samples));

scp.Start();
pause(args.SettlingTime);
gen.Start();

while ~scp.get_IsDataReady()
    pause(0.001);
end

raw = scp.GetData();
ch1 = double(raw.GetValue(int32(0)));
ch2 = double(raw.GetValue(int32(1)));

N = numel(ch1);
t = ((0:N-1) ./ actualSR) - (args.PreTriggerRatio * N / actualSR);

save(outCsv, 't', 'ch1', 'ch2');

end % function