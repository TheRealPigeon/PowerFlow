% calculateResults.m
% 在潮流计算收敛后，计算并整理所有最终结果。
% (版本 2.1: 修正了计算逻辑，使其与 performPowerFlow 的最终输出保持一致)
% 功能:
%   - 直接使用 performPowerFlow 中已精确计算的损耗。
%   - 补充计算每条支路的电压降落幅值(dV)及其横纵分量(dVx, dVy)。
%   - 汇总全网的总损耗、电源注入、总负荷等信息。
%   - 执行功率平衡校验。

function [updated_nodes, updated_branches, results] = calculateResults(nodes, branches)

    updated_branches = branches;
    
    % 直接使用从 performPowerFlow 传递过来的、已经过精确计算的损耗值
    total_P_loss = sum([updated_branches.P_loss]);
    total_Q_loss = sum([updated_branches.Q_loss]);
    
    % --- 1. 遍历每条支路，仅计算电压降落相关分量 ---
    for k = 1:length(updated_branches)
        from_idx = updated_branches(k).from_idx;
        to_idx = updated_branches(k).to_idx;
        
        V_from = nodes(from_idx).U * exp(1i * nodes(from_idx).theta_rad);
        V_to = nodes(to_idx).U * exp(1i * nodes(to_idx).theta_rad);
        
        % 计算复数电压降
        V_drop_complex = V_from - V_to;
        updated_branches(k).dV = abs(V_drop_complex); % 幅值降落 (kV)
        
        % 将电压降旋转到以始端电压为参考轴的坐标系
        rotator = exp(-1i * angle(V_from)); 
        V_drop_rotated = V_drop_complex * rotator;
        
        updated_branches(k).dVy = real(V_drop_rotated); % 纵分量 (kV)
        updated_branches(k).dVx = imag(V_drop_rotated); % 横分量 (kV)
    end
    
    % --- 2. 计算全网汇总信息 ---
    total_P_load_net = sum([nodes.P_load]);
    total_Q_load_net = sum([nodes.Q_load]);
    total_P_load_gross = sum([nodes.P_load_gross]);
    total_Q_load_gross = sum([nodes.Q_load_gross]);
    total_P_gen_der = sum([nodes.P_gen_der]);
    total_Q_gen_der = sum([nodes.Q_gen_der]);
    
    % 计算平衡节点注入功率 (从与平衡节点相连的支路潮流计算得到)
    slack_P_gen = 0;
    slack_Q_gen = 0;
    slack_bus_idx = find(strcmp({nodes.type}, 'Slack'), 1);
    
    for k = 1:length(updated_branches)
        if updated_branches(k).from_idx == slack_bus_idx
            slack_P_gen = slack_P_gen + updated_branches(k).P_flow_fwd;
            slack_Q_gen = slack_Q_gen + updated_branches(k).Q_flow_fwd;
        elseif updated_branches(k).to_idx == slack_bus_idx
            slack_P_gen = slack_P_gen + updated_branches(k).P_flow_bwd;
            slack_Q_gen = slack_Q_gen + updated_branches(k).Q_flow_bwd;
        end
    end

    % 计算有功网损率
    total_power_in = slack_P_gen + total_P_gen_der;
    if abs(total_power_in) < 1e-6
        network_loss_rate = 0;
    else
        network_loss_rate = (total_P_loss / total_power_in) * 100;
    end
    
    % 功率平衡校验 (总发电 - 总(净)负荷 - 总损耗)
    power_balance_P_check = (slack_P_gen + total_P_gen_der) - (total_P_load_net + total_P_loss);
    power_balance_Q_check = (slack_Q_gen + total_Q_gen_der) - (total_Q_load_net + total_Q_loss);

    % --- 3. 封装到 results 结构体 ---
    results.slack_P_gen = slack_P_gen;
    results.slack_Q_gen = slack_Q_gen;
    results.total_P_load_net = total_P_load_net;
    results.total_Q_load_net = total_Q_load_net;
    results.total_P_load_gross = total_P_load_gross;
    results.total_Q_load_gross = total_Q_load_gross;
    results.total_P_gen_der = total_P_gen_der;
    results.total_Q_gen_der = total_Q_gen_der;
    results.total_P_loss = total_P_loss;
    results.total_Q_loss = total_Q_loss;
    results.network_loss_rate = network_loss_rate;
    results.power_balance_P_check = power_balance_P_check;
    results.power_balance_Q_check = power_balance_Q_check;
    
    updated_nodes = nodes;
end
