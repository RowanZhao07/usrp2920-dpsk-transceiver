function result=USRP_recv(centerHz,numBlocks,radioIP,referenceFile,antennaPort)
% 从指定天线口采集复基带，再对每个完整采样块进行帧同步和译码。
cfg=lab_settings();
if nargin<1, centerHz=cfg.centerHz; end
if nargin<2, numBlocks=cfg.rxBlocks; end
if nargin<3, radioIP=cfg.rxIP; end
root=fileparts(mfilename('fullpath'));
if nargin<4 || isempty(referenceFile), referenceFile=cfg.referenceFile; end
if nargin<5, antennaPort=cfg.rxPort; end
antennaPort=validatestring(antennaPort,{'TX/RX','RX2'});
validateattributes(numBlocks,{'numeric'},{'scalar','integer','>=',1,'<=',60});
validateattributes(centerHz,{'numeric'},{'scalar','finite','>=',50e6,'<=',2.2e9});
ref=load(referenceFile,'SendBit');
ref=double(ref.SendBit(:).');
fprintf('本次逐帧误码率的参考文件：%s\n',referenceFile);
assert(~isempty(ref) && all(ref==0 | ref==1),'参考文件须包含二进制 SendBit。');
Fs=cfg.Fs; Rs=cfg.Rs; gain=cfg.rxGain; masterClockRate=cfg.masterClockHz;
disp('正在检测 USRP 设备...');
if isempty(radioIP)
    devices=findsdru();
else
    devices=findsdru(char(radioIP));
end
ok=strcmp({devices.Status},'Success') & strcmp({devices.Platform},'N200/N210/USRP2');
if ~any(ok)
    disp(devices);
    error('USRP_recv:Discovery','未发现可用的 N2xx 接收机。请核对本机有线网卡与接收机的 IP、设备型号和占用状态。');
elseif nnz(ok)>1
    disp({devices(ok).IPAddress});
    error('USRP_recv:MultipleRadios','发现多台接收机，请在 lab_settings.m 的 rxIP 中指定本机所接设备的 IP。');
end
radioIP=devices(ok).IPAddress;
fprintf('== USRP 设备已找到 ==\n平台类型：%s\n本机网线连接的接收机 IP：%s\n',devices(ok).Platform,radioIP);
disp('无线帧按中心频率和前导码接收，发送端设备 IP 由发送方设置。');
rx=comm.SDRuReceiver('Platform','N200/N210/USRP2','IPAddress',radioIP, ...
    'ReceiveAntennaPort',antennaPort,'CenterFrequency',centerHz,'Gain',gain, ...
    'MasterClockRate',masterClockRate,'DecimationFactor',masterClockRate/Fs, ...
    'SamplesPerFrame',Fs,'OutputDataType','double');
guard=onCleanup(@() release(rx));
setup(rx);
disp('== USRP 接收机初始化成功 ==');
disp('== 开始接收数据 ==');
fprintf('%s  %s  %.6f MHz  %d 秒采集目标\n',antennaPort,radioIP,centerHz/1e6,numBlocks);
iq=cell(numBlocks,1); overrun=false(numBlocks,1);
out=fullfile(root,'results','hardware');
if ~isfolder(out), mkdir(out); end
file=[tempname(out) '.mat'];
bits=cell(numBlocks,1); errors=nan(numBlocks,1); score=errors;
RecvCorr=cell(numBlocks,1);
start=errors; offsetHz=errors;
readError='';
for k=1:numBlocks
    try
        [s,n,lost]=rx();
    catch ME
        if k==1, rethrow(ME); end
        readError=ME.message;
        fprintf('[%d/%d] 读取中断，保留前 %d 块：%s\n',k,numBlocks,k-1,readError);
        break
    end
    iq{k}=s(1:double(n)); overrun(k)=logical(lost);
    if overrun(k) || numel(iq{k})~=Fs
        fprintf('[%d/%d] 采样不连续或长度不足，跳过。\n',k,numBlocks);
        drawnow limitrate
        continue
    end
    try
        [~,~,RecvCorr{k},~,bits{k},frame]=DpskSysRx(Fs,Rs,numel(ref),iq{k},true);
    catch ME
        fprintf('[%d/%d] 译码失败：%s\n',k,numBlocks,ME.message);
        drawnow limitrate
        continue
    end
    errors(k)=nnz(bits{k}~=ref);
    start(k)=frame.start; score(k)=frame.score; offsetHz(k)=frame.freqOffsetHz;
    fprintf('[%d/%d] 误码 %d/%d 位，BER %.3f，同步 %.3f，估计频偏 %.1f Hz\n', ...
        k,numBlocks,errors(k),numel(ref),errors(k)/numel(ref),score(k),offsetHz(k));
    drawnow limitrate
end
clear guard
verified=errors==0;
result=struct('file',file,'bits',{bits},'errors',errors,'verified',verified, ...
    'ber',errors/numel(ref),'RecvCorr',{RecvCorr}, ...
    'start',start,'score',score,'offsetHz',offsetHz,'overrun',overrun,'readError',readError);
save(file,'iq','overrun','radioIP','antennaPort','centerHz','Fs','Rs','gain','ref','referenceFile','result');
fprintf('与参考完全一致的采样块：%d/%d\n',nnz(verified),numBlocks);
publicFile=fullfile(root,'SendBit.mat');
if any(isfinite(errors) & errors>0) && isfile(publicFile)
    publicData=load(publicFile,'SendBit');
    if numel(publicData.SendBit)==numel(ref) && any(publicData.SendBit(:)~=ref(:))
        compare_rx_bits(result,publicFile);
    end
end
fprintf('数据已保存：%s\n',file);
try
    plot_usrp_rx(file);
catch ME
    warning('USRP_recv:Plot','绘图失败：%s。可用 plot_usrp_rx(result.file) 重画。',ME.message);
end
end
