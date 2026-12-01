function Result = USRPsend(PreviewOnly)
% USRPsend       按下列设置发射射频信号。
% USRPsend(true) 仅生成波形、绘图和保存数据，不访问或启动USRP。
if nargin<1, PreviewOnly=false; end
validateattributes(PreviewOnly,{'logical','numeric'},{'scalar','binary'});
PreviewOnly=logical(PreviewOnly);
root=fileparts(mfilename('fullpath'));

%% 实验参数：收发双方统一使用 1 GHz 中心频率
cfg=lab_settings();
SYS.USRPMasterClockRate=cfg.masterClockHz;
SYS.USRPCenterFrequency=cfg.centerHz;
SYS.USRPGain=cfg.txGain;
SYS.USRPFrontEndSampleRate=cfg.Fs;
SYS.SymbolRate=cfg.Rs;
SYS.NumTxFrame=cfg.txFrames;
SYS.IPAddress=cfg.txIP;
SYS.USRPInterpolationFactor=SYS.USRPMasterClockRate/SYS.USRPFrontEndSampleRate;
Fs=SYS.USRPFrontEndSampleRate;
Rs=SYS.SymbolRate;
SigLen=round(Fs/2);
assert(SYS.USRPInterpolationFactor==round(SYS.USRPInterpolationFactor), ...
    'USRP:Rate','主时钟与基带采样率之比必须为整数。');
assert(SigLen<=375000,'USRP:FrameLength','单次发送长度超过课程USRP帧长度限制。');

%% 在创建硬件对象之前完成数据准备、绘图与保存
[SendBit,SendBpsk,SendSig,MsgLen,TxInfo]=DpskSysTx( ...
    Fs,Rs,cfg.referenceFile,SigLen);
assert(all(isfinite(SendSig)) && max(abs(SendSig))<=1, ...
    'USRP:Amplitude','发射波形必须有限，幅度不能超过1。');
if ~exist(fullfile(root,'results'),'dir'), mkdir(fullfile(root,'results')); end
runDir=tempname(fullfile(root,'results'));
mkdir(runDir);
Result=struct('Mode','preview','Status','prepared', ...
    'CompletedFrames',0,'UnderrunFrames',0,'RequestedFrames',SYS.NumTxFrame, ...
    'OutputDirectory',runDir,'ErrorIdentifier','','ErrorMessage','');
if ~PreviewOnly, Result.Mode='hardware'; end
save(fullfile(runDir,'tx_data.mat'),'SYS','Fs','Rs','SigLen', ...
    'SendBit','SendBpsk','SendSig','MsgLen','TxInfo','Result');
fig=figure('Name','DPSK发送端波形','NumberTitle','off','Color','w', ...
    'Position',[80 80 1000 760]);
subplot(3,1,1); n=min(100,MsgLen);
stairs(1:n,SendBit(1:n),'LineWidth',1); ylim([-0.2 1.2]); grid on;
title('SendBit：原始信息比特（前100位）'); xlabel('比特序号'); ylabel('比特值');
subplot(3,1,2); n=min(160,numel(SendBpsk));
stairs(1:n,SendBpsk(1:n),'LineWidth',1); ylim([-1.3 1.3]); grid on;
title('SendBpsk：差分编码后的BPSK码元（前160个）'); xlabel('码元序号'); ylabel('幅度');
subplot(3,1,3);
plot((0:SigLen-1)/Fs,SendSig); ylim([-1 1]); grid on;
title(sprintf('SendSig：发送基带波形，峰值%.3f',max(abs(SendSig))));
xlabel('时间 / s'); ylabel('幅度');
drawnow;
saveas(fig,fullfile(runDir,'tx_waveforms.png'));
savefig(fig,fullfile(runDir,'tx_waveforms.fig'));
logfile=fullfile(runDir,'tx_log.txt');
logfid=fopen(logfile,'w','n','UTF-8');
assert(logfid>=0,'USRP:Log','无法创建运行日志。');
logCleanup=onCleanup(@() fclose(logfid));
logmsg(logfid,'信息长度%d位，每码元%d点，发送帧%d点，峰值%.3f。', ...
    MsgLen,TxInfo.SamplesPerSymbol,SigLen,TxInfo.ActualPeak);
logmsg(logfid,'结果目录：%s',runDir);
if PreviewOnly
    Result.Status='preview_complete';
    save(fullfile(runDir,'tx_data.mat'),'Result','-append');
    logmsg(logfid,'预览完成：未检测USRP，未发送射频信号。');
    return;
end

%% 设备选择：只使用检测成功的设备，不隐式挑选多台中的第一台
Tx=[];
try
    assert(exist('findsdru','file')~=0,'USRP:SupportPackage', ...
        '未找到findsdru，请检查USRP支持包。');
    if isempty(SYS.IPAddress)
        radios=findsdru();
    else
        radios=findsdru(SYS.IPAddress);
    end
    candidates=[];
    for k=1:numel(radios)
        if strcmp(radios(k).Status,'Success') && strcmp(radios(k).Platform,'N200/N210/USRP2')
            candidates=[candidates k]; %#ok<AGROW>
        end
    end
    assert(~isempty(candidates),'USRP:NotFound', ...
        '未发现可用USRP；请检查电源、网线、有线网卡IP和驱动。');
    if isempty(SYS.IPAddress)
        assert(isscalar(candidates),'USRP:AmbiguousDevice', ...
            '发现多台USRP，请在 lab_settings.m 的 txIP 中填写本机发送设备 IP。');
        selected=candidates(1);
    else
        match=false(size(candidates));
        for k=1:numel(candidates)
            match(k)=strcmp(char(radios(candidates(k)).IPAddress),SYS.IPAddress);
        end
        assert(nnz(match)==1,'USRP:IP','指定IP未对应到一台检测成功的设备。');
        selected=candidates(match);
    end
    SYS.Platform=char(radios(selected).Platform);
    SYS.IPAddress=char(radios(selected).IPAddress);
    assert(strcmp(SYS.Platform,'N200/N210/USRP2'),'USRP:Platform', ...
        '本程序按课程USRP-2920/N200系列配置；其他设备需重新核对主时钟。');
    save(fullfile(runDir,'tx_data.mat'),'SYS','-append');
    logmsg(logfid,'发送设备：%s，IP：%s',SYS.Platform,SYS.IPAddress);
    logmsg(logfid,'中心频率%.6f MHz，增益%.1f dB，基带采样率%.0f Hz。', ...
        SYS.USRPCenterFrequency/1e6,SYS.USRPGain,Fs);
    Tx=comm.SDRuTransmitter('Platform',SYS.Platform,'IPAddress',SYS.IPAddress, ...
        'MasterClockRate',SYS.USRPMasterClockRate, ...
        'CenterFrequency',SYS.USRPCenterFrequency,'Gain',SYS.USRPGain, ...
        'InterpolationFactor',SYS.USRPInterpolationFactor,'ChannelMapping',1);
    txCleanup=onCleanup(@() releaseQuietly(Tx));
    % SDRu接口使用复数列向量；虚部为零对应本实验实基带DPSK波形。
    txFrame=complex(SendSig(:),zeros(SigLen,1));
    logmsg(logfid,'开始发送：%d帧，每帧%.3f秒，名义总波形时长%.1f秒。', ...
        SYS.NumTxFrame,SigLen/Fs,SYS.NumTxFrame*SigLen/Fs);
    Result.Status='transmitting';
    for k=1:SYS.NumTxFrame
        underrun=step(Tx,txFrame);
        Result.CompletedFrames=k;
        if any(underrun(:))
            Result.UnderrunFrames=Result.UnderrunFrames+1;
            logmsg(logfid,'第%d帧欠载，流连续性受到影响。',k);
        elseif mod(k,10)==0 || k==1
            logmsg(logfid,'发送进度：%d/%d帧。',k,SYS.NumTxFrame);
        end
    end
    release(Tx);
    Result.Status='transmission_complete';
    save(fullfile(runDir,'tx_data.mat'),'SYS','Result','-append');
    logmsg(logfid,'发送结束：提交%d帧，出现欠载的帧数%d。', ...
        Result.CompletedFrames,Result.UnderrunFrames);
    logmsg(logfid,'接收端通过误码统计确认数据是否正确恢复。');
catch ME
    releaseQuietly(Tx);
    Result.Status='failed'; Result.ErrorIdentifier=ME.identifier;
    Result.ErrorMessage=ME.message;
    save(fullfile(runDir,'tx_data.mat'),'SYS','Result','-append');
    logmsg(logfid,'发送未完成：%s',ME.message);
    rethrow(ME);
end
end

function logmsg(fid,varargin)
message=sprintf(varargin{:});
fprintf('%s\n',message);
fprintf(fid,'%s\n',message);
end

function releaseQuietly(tx)
if ~isempty(tx)
    try
        release(tx);
    catch
        % 清理时保留原有异常，避免释放失败覆盖实际运行错误。
    end
end
end
