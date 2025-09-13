% performPowerFlow.m
% 执行前推回代法潮流计算。
% (版本 2.1: 修正了最终线路潮流计算的符号错误)
% 功能:
%   - 通过迭代执行回代和前推过程，求解网络潮流。
%   - 监控电压收敛性，并在达到精度要求后停止。
%   - 在收敛后，精确计算所有支路的双向功率流和损耗。
%   - 末端注入功率 S_bwd 的计算公式为 V_j * conj(I_series - V_j * Y_shunt/2)，
%     之前的版本中 I_series 被错误地取了负号。

function [nodes, branches, iter_results] = performPowerFlow(nodes, branches, branch_order_backward, branch_order_forward, epsilon, fid_out)

    max_iterations = 100;
    iter_results = [];

    num_branches = length(branches);

    if isempty(branches) || num_branches == 0
        if fid_out ~= -1, fprintf(fid_out, '网络中没有支路，潮流计算已跳过。\n'); end
        return; 
    end

    if fid_out ~= -1
        fprintf(fid_out, '\n=== 潮流计算中间结果 ===\n');
        fprintf(fid_out, '迭代次数 | 最大电压幅值差 (kV) | 发生节点ID\n');
        fprintf(fid_out, '------------------------------------------------\n');
    end

    node_P_load_fixed = [nodes.P_load];
    node_Q_load_fixed = [nodes.Q_load];

    % --- 开始迭代循环 ---
    for iter = 1:max_iterations
        old_U_values = [nodes.U];

        % 1. 回代过程 (Backward Sweep)
        for b = 1:num_branches
            branches(b).P_flow_fwd = 0;
            branches(b).Q_flow_fwd = 0;
        end
        
        for k_br = 1:num_branches
            br_idx = branch_order_backward(k_br);
            i = branches(br_idx).from_idx;
            j = branches(br_idx).to_idx;

            V_j_complex = nodes(j).U * exp(1i * nodes(j).theta_rad);
            S_j_downstream = (node_P_load_fixed(j) + 1i*node_Q_load_fixed(j)); 

            for child_node_idx_of_j = nodes(j).children_idx
                br_jk_idx = find([branches.from_idx] == j & [branches.to_idx] == child_node_idx_of_j, 1);
                if ~isempty(br_jk_idx)
                    S_j_downstream = S_j_downstream + (branches(br_jk_idx).P_flow_fwd + 1i*branches(br_jk_idx).Q_flow_fwd);
                end
            end

            if branches(br_idx).is_transformer
                if abs(V_j_complex) < 1e-6, error('节点 %d (ID: %d) 电压过低。', j, nodes(j).id); end
                I_LV_side = conj(S_j_downstream / V_j_complex);
                I_HV_referred = I_LV_side / branches(br_idx).k_ratio;
                Z_T = branches(br_idx).R + 1i*branches(br_idx).X;
                S_loss_copper = abs(I_HV_referred)^2 * Z_T;
                S_ij_sending = S_j_downstream + S_loss_copper + (branches(br_idx).P0 + 1i*branches(br_idx).Q0);
                branches(br_idx).P_flow_fwd = real(S_ij_sending);
                branches(br_idx).Q_flow_fwd = imag(S_ij_sending);
            else % Pi Model
                if abs(V_j_complex) < 1e-6, error('节点 %d (ID: %d) 电压过低。', j, nodes(j).id); end
                Y_shunt_half = 1i * branches(br_idx).B_L_half;
                S_j_out = S_j_downstream + abs(V_j_complex)^2 * conj(Y_shunt_half);
                I_ij_series = conj(S_j_out / V_j_complex);
                Z_line = branches(br_idx).R + 1i*branches(br_idx).X;
                S_loss_series = abs(I_ij_series)^2 * Z_line;
                S_ij_sending = S_j_out + S_loss_series;
                branches(br_idx).P_flow_fwd = real(S_ij_sending);
                branches(br_idx).Q_flow_fwd = imag(S_ij_sending);
            end
        end

        % 2. 前推过程 (Forward Sweep)
        for k_br = 1:num_branches
            br_idx = branch_order_forward(k_br);
            i = branches(br_idx).from_idx;
            j = branches(br_idx).to_idx;

            V_i_complex = nodes(i).U * exp(1i * nodes(i).theta_rad);
            S_ij_flow = branches(br_idx).P_flow_fwd + 1i*branches(br_idx).Q_flow_fwd;

            if abs(V_i_complex) < 1e-6, error('节点 %d (ID: %d) 电压过低。', i, nodes(i).id); end
            if branches(br_idx).is_transformer
                S_series_part = S_ij_flow - (branches(br_idx).P0 + 1i*branches(br_idx).Q0);
                I_HV_referred = conj(S_series_part / V_i_complex);
                Z_T = branches(br_idx).R + 1i*branches(br_idx).X;
                V_j_referred_to_HV = V_i_complex - I_HV_referred * Z_T;
                V_j_new_complex = V_j_referred_to_HV / branches(br_idx).k_ratio;
            else % Pi Model
                Y_shunt_half = 1i * branches(br_idx).B_L_half;
                S_series_part = S_ij_flow - abs(V_i_complex)^2 * conj(Y_shunt_half);
                I_ij_series = conj(S_series_part / V_i_complex);
                Z_line = branches(br_idx).R + 1i*branches(br_idx).X;
                V_j_new_complex = V_i_complex - I_ij_series * Z_line;
            end
            nodes(j).U = abs(V_j_new_complex);
            nodes(j).theta_rad = angle(V_j_new_complex);
        end

        % 3. 收敛性检查
        current_U_values = [nodes.U];
        voltage_diff = abs(current_U_values - old_U_values);
        [max_diff_val, max_diff_node_idx] = max(voltage_diff);
        max_diff_node_id = nodes(max_diff_node_idx).id;

        if fid_out ~= -1
            fprintf(fid_out, '%8d | %20.6f | %12d\n', iter, max_diff_val, max_diff_node_id);
        end
        iter_results(iter).max_diff = max_diff_val;

        if max_diff_val < epsilon
            if fid_out ~= -1
                fprintf(fid_out, '------------------------------------------------\n');
                fprintf(fid_out, '潮流计算在第 %d 次迭代后收敛，达到精度要求 (%.6f < %.6f)。\n', iter, max_diff_val, epsilon);
            end
            break;
        end
    end

    if iter == max_iterations
        warning('潮流计算未在最大迭代次数 %d 内收敛。最终最大电压幅值差为 %.6f。', max_iterations, max_diff_val);
        if fid_out ~= -1, fprintf(fid_out, '\n警告：潮流计算未在最大迭代次数 %d 内收敛。最终最大电压幅值差为 %.6f。\n', max_iterations, max_diff_val); end
    end

    % =====================================================================
    %  4. 最终计算 (Final Calculation) - 使用最终电压精确计算
    % =====================================================================
    for br_idx = 1:num_branches
        i = branches(br_idx).from_idx;
        j = branches(br_idx).to_idx;
        V_i_final = nodes(i).U * exp(1i * nodes(i).theta_rad);
        V_j_final = nodes(j).U * exp(1i * nodes(j).theta_rad);
        
        Z_branch = branches(br_idx).R + 1i*branches(br_idx).X;

        if branches(br_idx).is_transformer
            k_ratio = branches(br_idx).k_ratio;
            I_HV_final = (V_i_final - V_j_final * k_ratio) / Z_branch;
            I_LV_final = I_HV_final * k_ratio;
            S_fwd_final = V_i_final * conj(I_HV_final) + (branches(br_idx).P0 + 1i*branches(br_idx).Q0);
            S_bwd_final = V_j_final * conj(I_LV_final);
        else % 线路 Pi 模型
            Y_shunt_half = 1i * branches(br_idx).B_L_half;
            I_series_final = (V_i_final - V_j_final) / Z_branch;
            S_fwd_final = V_i_final * conj(I_series_final + V_i_final * conj(Y_shunt_half));
            
            % ============================================================
            %  核心修正点: 修正末端功率计算的符号错误
            %  旧的错误代码: S_bwd_final = V_j_final * conj(-I_series_final + V_j_final * conj(Y_shunt_half));
            %  正确的公式: S_{ji} = V_j * conj(I_{ij} - I_{j_shunt})
            % ============================================================
            S_bwd_final = V_j_final * conj(I_series_final - V_j_final * conj(Y_shunt_half));
        end
        
        branches(br_idx).P_flow_fwd = real(S_fwd_final);
        branches(br_idx).Q_flow_fwd = imag(S_fwd_final);
        branches(br_idx).P_flow_bwd = real(S_bwd_final);
        branches(br_idx).Q_flow_bwd = imag(S_bwd_final);
        
        S_loss_final = S_fwd_final - S_bwd_final;
        branches(br_idx).P_loss = real(S_loss_final);
        branches(br_idx).Q_loss = imag(S_loss_final);
    end
end
