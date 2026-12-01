%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%  FileName:            DpskSysRx.m
%  Description:         DPSK系统接收机
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%  Parameter List:       
%       Output Parameter
%           RecvSigFiltered     接收信号滤波
%           RecvDpskDemod       DPSK解调信号
%           RecvCorr            同步码相关结果
%           RecvSymbolSampled   码元抽样
%           RecvBit             接收到的比特
%       Input Parameter
%           Fs          采样率
%           Rs          码元速率
%           MsgLen      比特数据源长度
%           RecvSig     接收信号

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
function [RecvSigFiltered,RecvDpskDemod,RecvCorr,RecvSymbolSampled,RecvBit,frame] = DpskSysRx(Fs,Rs,MsgLen,RecvSig,wideSearch)
if nargin < 5, wideSearch=false; end
frame=struct();
UpSampleRate=Fs/Rs;
Ts=UpSampleRate; % 每码元采样点数
SymbolLen = (MsgLen+6)*2;
CoderConstraint = 7;%  约束长度 
Rolloff=1;
Preamble=[1 1 1 1 0 1 0 1 1 0 0 1 0 0 0 0];
PreambleSig=[-1 -1 -1 -1 +1 -1 +1 -1 -1 +1 +1 -1 +1 +1 +1 +1];
PreambleLen = 16;
FilterSymbolLen = 6;

%% 接收处理
% RRC filtering
RecvSig = RecvSig(:).';
assert(Ts == fix(Ts) && Ts > 0, 'Fs/Rs must be a positive integer.');
% RRC脉冲：在零点和可去奇点处使用解析极限。
t=(-FilterSymbolLen*UpSampleRate/2:FilterSymbolLen*UpSampleRate/2)/UpSampleRate;
g=zeros(size(t));
for k=1:length(t)
    u=t(k);
    if abs(u)<1e-12
        g(k)=1+Rolloff*(4/pi-1);
    elseif abs(abs(4*Rolloff*u)-1)<1e-10
        g(k)=Rolloff/sqrt(2)*((1+2/pi)*sin(pi/(4*Rolloff)) ...
            +(1-2/pi)*cos(pi/(4*Rolloff)));
    else
        g(k)=(sin(pi*(1-Rolloff)*u)+4*Rolloff*u*cos(pi*(1+Rolloff)*u)) ...
            /(pi*u*(1-(4*Rolloff*u)^2));
    end
end
g=g/sqrt(sum(g.^2))*sqrt(UpSampleRate);
RecvSigFiltered=conv(RecvSig,conj(g(end:-1:1)));


% differential decoding
% 相隔一个码元共轭相乘，输出索引对应较早的那个样本。
diffIQ=conj(RecvSigFiltered(1:end-Ts)).*RecvSigFiltered(Ts+1:end);
RecvDpskDemod=real(diffIQ);


% preamble search
% 搜索窗口覆盖5 ms时偏以及收发滤波延迟。
SearchLen=min(floor(0.005*Fs)+FilterSymbolLen*Ts+Ts, ...
    length(RecvDpskDemod)-(PreambleLen+SymbolLen-1)*Ts);
if SearchLen < 1
    error('DpskSysRx:ShortFrame','接收数据不足以容纳完整帧。');
end
if wideSearch
    % 仅搜索能容纳完整数据、且抽样不依赖卷积补零的位置。
    count=numel(RecvSig)-Ts-(PreambleLen+SymbolLen-1)*Ts;
    if count<1, error('DpskSysRx:ShortFrame','采样块太短。'); end
    cross=zeros(1,count);
    energy=zeros(1,count);
    for n=1:PreambleLen
        v=diffIQ((1:count)+(n-1)*Ts);
        cross=cross+PreambleSig(n)*v;
        energy=energy+abs(v).^2;
    end
    % 用前导一致性选峰；低能量区加底限，抑制静默区伪峰。
    RecvCorr=abs(cross).^2./(PreambleLen*max(energy,max(max(energy)*0.05,realmin)));
    [frame.score,pos]=max(RecvCorr);
    frame.start=pos;
    phase=angle(cross(pos));
    frame.freqOffsetHz=phase*Rs/(2*pi);
    RecvDpskDemod=real(diffIQ*exp(-1i*phase));
else
RecvCorr=zeros(1,SearchLen);
for k=1:SearchLen
    RecvCorr(k)=sum(RecvDpskDemod(k+(0:PreambleLen-1)*Ts).*PreambleSig);
end
[~,pos]=max(RecvCorr);
end
% 相关曲线保留至少10000点；搜索窗口之外补零用于显示。
if length(RecvCorr)<10000
    RecvCorr(1,10000)=0;
end


% sampled symbol
posData=pos+PreambleLen*Ts;
RecvSymbolSampled=RecvDpskDemod(posData+(0:SymbolLen-1)*Ts);


% convolutional decoding
% 保留连续值作为软判决输入，0对应正值，1对应负值。
trel=poly2trellis(CoderConstraint,[171 133]);
RecvBit=vitdec(RecvSymbolSampled,trel,5*CoderConstraint,'term','unquant');
RecvBit=RecvBit(1:MsgLen);

end
    

