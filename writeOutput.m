% writeOutput.m
% 将所有最终的潮流计算结果以结构化、对齐的格式写入指定的文本文件。
%
% 功能:
%   1. 接收一个文件标识符(fid)以及计算结果数据(nodes, branches, results)。
%   2. 将节点结果(电压幅值、相角)格式化输出。
%   3. 将支路结果(双向潮流、损耗、电压降落)格式化输出。
%   4. 将全网汇总结果(电源出力、总负荷、总损耗、网损率、功率平衡检查)格式化输出。
%   5. 所有输出均有清晰的表头和单位说明，列格式对齐以增强可读性。

function writeOutput(fid, nodes, branches, results)

    % 检查文件标识符是否有效
    if fid == -1
        error('writeOutput:InvalidFileID', '传入的文件标识符无效，无法写入文件。');
    end

    fprintf(fid, '\n==================================================\n');
    fprintf(fid, '           电力系统潮流计算最终结果报告\n');
    fprintf(fid, '==================================================\n');

    % --- 1. 节点结果 ---
    fprintf(fid, '\n--- [ 节点信息 ] ---\n\n');
    fprintf(fid, ' 节点ID | 电压幅值 (kV) | 电压相角 (度) \n');
    fprintf(fid, '--------+---------------+-----------------\n');
    for k = 1:length(nodes)
        fprintf(fid, ' %-6d | %13.4f | %15.4f \n', ...
                nodes(k).id, nodes(k).U, rad2deg(nodes(k).theta_rad));
    end

    % --- 2. 支路结果 ---
    fprintf(fid, '\n\n--- [ 支路信息 ] ---\n\n');
    fprintf(fid, ' 支路 (始-末) | 始端 P (MW)  | 始端 Q (MVar) | 末端 P (MW)  | 末端 Q (MVar) | 损耗 P (kW)   | 损耗 Q (kVar)  | 幅值降落(V) | 降落横分量(V) | 降落纵分量(V)\n');
    fprintf(fid, '----------------+--------------+---------------+--------------+---------------+---------------+----------------+-------------+---------------+---------------\n');
    for k = 1:length(branches)
        from_id = nodes(branches(k).from_idx).id;
        to_id = nodes(branches(k).to_idx).id;
        
        % 注意：为了更直观，将损耗单位从MW/MVar转换为kW/kVar
        fprintf(fid, ' %3d - %-3d      | %12.4f | %13.4f | %12.4f | %13.4f | %13.4f | %14.4f | %11.2f | %13.2f | %13.2f\n', ...
                from_id, to_id, ...
                branches(k).P_flow_fwd, branches(k).Q_flow_fwd, ...
                branches(k).P_flow_bwd, branches(k).Q_flow_bwd, ...
                branches(k).P_loss * 1000, branches(k).Q_loss * 1000, ...
                branches(k).dV * 1000, branches(k).dVx * 1000, branches(k).dVy * 1000); % 将kV降落转换为V
    end

    % --- 3. 全网结果汇总 ---
    fprintf(fid, '\n\n--- [ 全网汇总信息 ] ---\n\n');
    fprintf(fid, '   电源有功总出力 (Slack Gen P)   : %16.4f MW\n', results.slack_P_gen);
    fprintf(fid, '   电源无功总出力 (Slack Gen Q)   : %16.4f MVar\n', results.slack_Q_gen);
    fprintf(fid, '   DER 有功总出力 (DER Gen P)       : %16.4f MW\n', results.total_P_gen_der);
    fprintf(fid, '   DER 无功总出力 (DER Gen Q)       : %16.4f MVar\n', results.total_Q_gen_der);
    fprintf(fid, '   ------------------------------------------------------\n');
    fprintf(fid, '   原始有功总负荷 (Gross Load P)    : %16.4f MW\n', results.total_P_load_gross);
    fprintf(fid, '   原始无功总负荷 (Gross Load Q)    : %16.4f MVar\n', results.total_Q_load_gross);
    fprintf(fid, '   净有功总负荷 (Net Load P)        : %16.4f MW\n', results.total_P_load_net);
    fprintf(fid, '   净无功总负荷 (Net Load Q)        : %16.4f MVar\n', results.total_Q_load_net);
    fprintf(fid, '   ------------------------------------------------------\n');
    fprintf(fid, '   全网有功总损耗 (Total Loss P)    : %16.4f MW\n', results.total_P_loss);
    fprintf(fid, '   全网无功总损耗 (Total Loss Q)    : %16.4f MVar\n', results.total_Q_loss);
    fprintf(fid, '   全网有功网损率 (Loss Rate %%)     : %16.4f %%\n', results.network_loss_rate);
    fprintf(fid, '\n');
    
    % --- 4. 功率平衡校验 ---
    fprintf(fid, '--- [ 功率平衡校验 ] ---\n');
    fprintf(fid, '   (总发电 - 总负荷 - 总损耗) 应接近于零\n\n');
    fprintf(fid, '   有功功率不平衡量 (P Balance)   : %16.6f MW\n', results.power_balance_P_check);
    fprintf(fid, '   无功功率不平衡量 (Q Balance)   : %16.6f MVar\n', results.power_balance_Q_check);

    fprintf(fid, '\n==================================================\n');
    fprintf(fid, '                 报告生成完毕\n');
    fprintf(fid, '==================================================\n');
end
