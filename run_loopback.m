% 离线自检：给一帧基带波形加入时延、相位差和频偏，再逐位核对。
cfg = lab_settings();
[expected,~,wave,numBits] = DpskSysTx(cfg.Fs,cfg.Rs,cfg.referenceFile,round(cfg.Fs/2));
offsetHz = 1100;
delaySamples = 7000;
samples = [zeros(1,delaySamples),wave];
t = (0:numel(samples)-1)/cfg.Fs;
samples = samples .* exp(1i*(0.65+2*pi*offsetHz*t));
[~,~,~,~,decoded,frame] = DpskSysRx(cfg.Fs,cfg.Rs,numBits,samples,true);
numErrors = nnz(decoded~=expected);
fprintf('离线回环：误码 %d/%d，前导相关 %.3f，估计频偏 %.1f Hz。\n', ...
    numErrors,numBits,frame.score,frame.freqOffsetHz);
assert(numErrors==0,'离线回环逐位比对失败。');
