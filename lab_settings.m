function cfg = lab_settings()
% 两台电脑使用相同的中心频率与信息序列，各自连接本地 USRP。
root = fileparts(mfilename('fullpath'));
cfg.referenceFile = fullfile(root, 'SendBit.mat'); % 或 TeamCheck_1130.mat
cfg.centerHz = 1e9;          % Hz，本场实验所有收发设备统一使用 1 GHz
cfg.Fs = 200e3;              % 基带采样率，Hz
cfg.Rs = 10e3;               % 码元速率，Baud
cfg.masterClockHz = 100e6;
cfg.txGain = 30;             % dB
cfg.rxGain = 30;             % dB
cfg.txIP = '';               % 空值表示自动发现本机所接设备
cfg.rxIP = '';
cfg.rxPort = 'RX2';          % RX1/TX1 插口对应 'TX/RX'
cfg.txFrames = 100;          % 每帧 0.5 秒
cfg.rxBlocks = 30;           % 每块 1 秒
end
