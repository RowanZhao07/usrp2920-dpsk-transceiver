function counts=compare_rx_bits(result,referenceFile)
% 将有效采样块的译码结果与指定文件逐位比较；空块不计入统计。
data=load(referenceFile,'SendBit');
expected=data.SendBit(:);
counts=nan(size(result.bits));
for k=1:numel(result.bits)
    decoded=result.bits{k};
    if ~isempty(decoded) && numel(decoded)==numel(expected)
        counts(k)=nnz(decoded(:)~=expected);
    end
end
valid=isfinite(counts);
fprintf('参考 %s：%d/%d 个可比较块完全匹配，合计相差 %d/%d 位。\n', ...
    referenceFile,nnz(counts==0),nnz(valid),sum(counts(valid)),nnz(valid)*numel(expected));
end
