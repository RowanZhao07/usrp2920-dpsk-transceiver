function [SendBit,SendBpsk,SendSig,MsgLen,TxInfo] = DpskSysTx(Fs,Rs,SFile,SigLen)
% DPSK发送机：卷积编码、前导码、差分编码、映射、上采样和RRC成形。
% 前四个输出与课程原接口一致；TxInfo供发送记录使用。
validateattributes(Fs,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(Rs,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(SigLen,{'numeric'},{'scalar','integer','positive'});
L=Fs/Rs;
assert(L>=1 && abs(L-round(L))<1e-10,'DPSK:SampleRate','Fs/Rs必须是正整数。');
L=round(L);
input=load(SFile,'SendBit');
assert(isfield(input,'SendBit'),'DPSK:DataFile','数据文件缺少SendBit。');
SendBit=double(input.SendBit(:).');
assert(~isempty(SendBit) && all(SendBit==0 | SendBit==1), ...
    'DPSK:Bits','SendBit必须是非空二进制比特序列。');
MsgLen=numel(SendBit);
CoderConstraint=7;
Preamble=[1 1 1 1 0 1 0 1 1 0 0 1 0 0 0 0];
Rolloff=1;
FilterSymbolLen=6;
assert(exist('poly2trellis','file')~=0 && exist('convenc','file')~=0, ...
    'DPSK:Toolbox','需要Communications Toolbox中的poly2trellis和convenc。');
trel=poly2trellis(CoderConstraint,[171 133]);
code=convenc([SendBit zeros(1,CoderConstraint-1)],trel);
data=[Preamble code(:).'];
diffBit=zeros(1,numel(data)+1);
for k=1:numel(data)
    diffBit(k+1)=xor(diffBit(k),data(k));
end
SendBpsk=1-2*diffBit;
% 与课程发送端一致，首个非零上采样点位于第L点。
up=zeros(1,numel(SendBpsk)*L);
up(L:L:end)=SendBpsk;
assert(exist('rcosdesign','file')~=0,'DPSK:PulseShaping', ...
    '需要Signal Processing Toolbox中的rcosdesign函数。');
h=rcosdesign(Rolloff,FilterSymbolLen,L,'sqrt');
% 不把成形系数额外乘以20；整体波形统一缩放，防止硬件幅度过载。
shaped=conv(up,h);
ActiveSamples=numel(shaped);
assert(ActiveSamples<=SigLen,'DPSK:FrameLength', ...
    'SigLen=%d不足以容纳完整波形%d点，请增加SigLen。',SigLen,ActiveSamples);
rawPeak=max(abs(shaped));
assert(isfinite(rawPeak) && rawPeak>0,'DPSK:Waveform','成形波形无效。');
TargetPeak=0.7;
SendSig=[shaped*(TargetPeak/rawPeak) zeros(1,SigLen-ActiveSamples)];
TxInfo=struct('SamplesPerSymbol',L,'ConstraintLength',CoderConstraint, ...
    'GeneratorsOctal',[171 133],'TailBits',6,'CodeBits',numel(code), ...
    'Preamble',Preamble,'Rolloff',Rolloff,'FilterSpanSymbols',FilterSymbolLen, ...
    'FilterLength',numel(h),'ActiveSamples',ActiveSamples, ...
    'FrameSamples',SigLen,'TargetPeak',TargetPeak,'ActualPeak',max(abs(SendSig)));
end
