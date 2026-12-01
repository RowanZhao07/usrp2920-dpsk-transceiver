function fig=plot_usrp_rx(file,k)
% 重放采集文件中的一块接收数据；默认显示最后一个完成译码的块。
s=load(file,'iq','Fs','Rs','ref','result','referenceFile');
r=s.result;
if nargin<2, k=find(isfinite(r.errors),1,'last'); end
fig=[];
if isempty(k)
    fprintf('本次没有可供比较的完整译码块。\n'); return
end
validateattributes(k,{'numeric'},{'scalar','integer','>=',1,'<=',numel(r.bits)});
if isempty(r.bits{k}), error('该块没有可用的译码结果。'); end
ref=double(s.ref(:)); bits=double(r.bits{k}(:));
delta=bits-ref;
ber=nnz(delta)/numel(ref);
[~,name,ext]=fileparts(s.referenceFile);
fig=figure('Name','DPSK 接收端波形','NumberTitle','off','Color','w',...
    'Position',[40 50 1250 800]);
t=tiledlayout(fig,4,2,'TileSpacing','compact','Padding','compact');
title(t,sprintf('DPSK 接收端  |  采样块 %d/%d  |  参考 %s%s',k,numel(r.bits),name,ext),'Interpreter','none');
ax=nexttile(t); sig=s.iq{k};
plot(ax,(0:numel(sig)-1)/s.Fs,abs(sig)); grid(ax,'on'); axis(ax,'tight');
xlabel(ax,'时间 / s'); ylabel(ax,'基带幅度'); title(ax,'天线实采波形 |I+jQ|');
[filtered,demod,corr,symbols,~,frame]=DpskSysRx(s.Fs,s.Rs,numel(ref),sig,true);
if isfield(r,'RecvCorr'), corr=r.RecvCorr{k}; end
ax=nexttile(t); plot(ax,corr); hold(ax,'on');
plot(ax,frame.start,corr(frame.start),'ro'); grid(ax,'on'); axis(ax,'tight');
xlabel(ax,'候选起点 / 采样点'); ylabel(ax,'归一化相关值'); title(ax,'前导码相关 RecvCorr（圆点为选中峰）');
span=frame.start:min(numel(demod),frame.start+80*s.Fs/s.Rs-1);
timeMs=(span-frame.start)*1000/s.Fs;
ax=nexttile(t); plot(ax,timeMs,abs(filtered(span))); grid(ax,'on'); axis(ax,'tight');
xlabel(ax,'距同步位置 / ms'); ylabel(ax,'幅度'); title(ax,'匹配滤波输出 |RecvSigFiltered|');
ax=nexttile(t); plot(ax,timeMs,demod(span)); grid(ax,'on'); axis(ax,'tight');
xlabel(ax,'距同步位置 / ms'); ylabel(ax,'幅度'); title(ax,'差分解调 RecvDpskDemod');
ax=nexttile(t); m=min(100,numel(symbols)); stem(ax,1:m,symbols(1:m),'.'); grid(ax,'on');
xlabel(ax,'数据码元序号'); ylabel(ax,'抽样值'); title(ax,sprintf('RecvSymbolSampled 前 %d 个码元',m));
ax=nexttile(t); n=min(100,numel(bits)); idx=1:n;
stairs(ax,idx,ref(idx),'LineWidth',1.8); hold(ax,'on');
stairs(ax,idx,bits(idx),'--','LineWidth',1.2); grid(ax,'on');
legend(ax,{'参考 SendBit','译码 RecvBit'},'Location','eastoutside');
ylim(ax,[-0.2 1.2]); yticks(ax,[0 1]); xlabel(ax,'比特序号'); ylabel(ax,'比特值');
title(ax,sprintf('前 %d 位参考与译码比特',n));
ax=nexttile(t); stairs(ax,delta); grid(ax,'on'); axis(ax,'tight');
ylim(ax,[-1.2 1.2]); yticks(ax,[-1 0 1]); xlabel(ax,'比特序号'); ylabel(ax,'译码 − 参考');
title(ax,sprintf('RecvBit - SendBit  |  相差 %d/%d 位  |  BER = %.3f',nnz(delta),numel(ref),ber));
ax=nexttile(t); plot(ax,1:numel(r.bits),r.errors/numel(ref),'o-'); grid(ax,'on');
ylim(ax,[-0.04 1.04]); xlabel(ax,'采样块序号'); ylabel(ax,'误码率');
title(ax,'本次各块误码率（缺点表示跳过该块）');
for panel=reshape(findall(fig,'Type','axes'),1,[])
    panel.Toolbar.Visible='off';
end
drawnow;
[folder,basename]=fileparts(file);
png=fullfile(folder,sprintf('%s_rx_%02d.png',basename,k));
exportgraphics(fig,png,'Resolution',150);
fprintf('接收波形图已保存：%s\n',png);
end
