% main_power_flow.m
% 主脚本文件，用于执行电力系统配电网潮流计算
% (版本：最终修复版)
% 功能：
%   - 实现了对函数调用的关键修正，确保计算结果正确传递。
%   - 兼容含或不含DER的输入文件，并能进行自动对比分析。

function main_power_flow()
    % --- 初始化环境 ---
    clc;
    clear;
    close all;

    % --- 默认设置 ---
    input_file_name = 'input.txt';
    output_file_name = 'output.txt';
    enable_plotting = true; % 是否开启绘图功能

    % --- 确定输入输出文件的完整路径 ---
    base_dir = pwd; 
    input_full_path = fullfile(base_dir, input_file_name);
    output_full_path = fullfile(base_dir, output_file_name);

    % --- 潮流计算主流程 ---
    fid_out = -1; % 初始化文件句柄为一个无效值
    try
        % 1. 读取输入文件 (兼容新旧格式)
        fprintf('正在读取输入文件: %s...\n', input_full_path);
        [control_params, node_data_raw, line_data_raw, transformer_data_raw, der_data_raw] = readInput(input_full_path);
        
        n_nodes = control_params(1);
        n_lines = control_params(2);
        n_transformers = control_params(3);
        epsilon = control_params(4);
        n_ders = control_params(5);
        
        % 2. 初始化输出文件
        fid_out = fopen(output_full_path, 'w', 'n', 'UTF-8');
        if fid_out == -1, error('无法创建或打开输出文件: %s', output_full_path); end
        
        fprintf(fid_out, '==================================================\n');
        if n_ders > 0
            fprintf(fid_out, '     电力系统潮流计算结果 (含分布式电源DER)\n');
        else
            fprintf(fid_out, '     电力系统潮流计算结果 (基准情况)\n');
        end
        fprintf(fid_out, '==================================================\n\n');

        % --- 主潮流计算 ---
        fprintf('正在建立网络拓扑...\n');
        % 3. 建立网络结构 (传入der_data, 如果为空则不处理)
        [nodes, branches, branch_order_backward, branch_order_forward] = setupNetwork(n_nodes, n_lines, n_transformers, node_data_raw, line_data_raw, transformer_data_raw, der_data_raw);
        
        fprintf('正在进行潮流计算...\n');
        % 4. 执行前推回代潮流计算
        [nodes_final, branches_final, ~] = performPowerFlow(nodes, branches, branch_order_backward, branch_order_forward, epsilon, fid_out);
        
        fprintf('正在计算最终潮流分布和损耗...\n');
        % 5. 计算详细结果 (电压降落、汇总信息等)
        % =======================================================================
        %  核心修正 #1: 正确接收所有返回值，特别是包含 'dV' 字段的 'branches_with_results'
        % =======================================================================
        [~, branches_with_results, results] = calculateResults(nodes_final, branches_final);
        
        fprintf('正在将结果写入文件: %s...\n', output_full_path);
        % 6. 将结果写入输出文件
        % =======================================================================
        %  核心修正 #2: 必须传入更新后的 'branches_with_results' 变量
        % =======================================================================
        writeOutput(fid_out, nodes_final, branches_with_results, results);
        
        if enable_plotting
            fprintf('正在绘制潮流计算结果...\n');
            % 7. 结果可视化
            plotResults(nodes_final, branches_with_results); % 同样使用更新后的branches
        end

        % --- 扩展要求：如果存在DER，自动进行对比分析 ---
        if n_ders > 0
            fprintf('\n\n--- 检测到DER输入，自动进行对比分析 ---\n\n');
            
            fprintf('正在计算基准情况 (无DER) 的潮流...\n');
            
            [nodes_base, branches_base] = setupNetwork(n_nodes, n_lines, n_transformers, node_data_raw, line_data_raw, transformer_data_raw, {});
            [nodes_base_final, branches_base_final, ~] = performPowerFlow(nodes_base, branches_base, branch_order_backward, branch_order_forward, epsilon, -1);
            
            % =======================================================================
            %  核心修正 #3: 对比分析部分也进行同样修正，确保获取正确的基准结果
            % =======================================================================
            [~, ~, results_base] = calculateResults(nodes_base_final, branches_base_final);

            % --- 输出对比结果 ---
            fprintf(fid_out, '\n\n==================================================\n');
            fprintf(fid_out, '         扩展要求：DER接入前后对比分析\n');
            fprintf(fid_out, '==================================================\n');
            
            fprintf('\n----- 节点电压对比 (幅值) -----\n');
            fprintf(fid_out, '\n----- 节点电压对比 (幅值) -----\n');
            fprintf('节点号 | 原始电压(kV) | DER接入后电压(kV) | 变化量(kV)\n');
            fprintf(fid_out, '节点号 | 原始电压(kV) | DER接入后电压(kV) | 变化量(kV)\n');
            fprintf('------------------------------------------------------------\n');
            fprintf(fid_out, '------------------------------------------------------------\n');
            for k = 1:n_nodes
                delta_U = nodes_final(k).U - nodes_base_final(k).U;
                fprintf('%5d | %12.4f | %17.4f | %+10.4f\n', nodes_final(k).id, nodes_base_final(k).U, nodes_final(k).U, delta_U);
                fprintf(fid_out, '%5d | %12.4f | %17.4f | %+10.4f\n', nodes_final(k).id, nodes_base_final(k).U, nodes_final(k).U, delta_U);
            end
            
            fprintf('\n----- 全网损耗对比 -----\n');
            fprintf(fid_out, '\n----- 全网损耗对比 -----\n');
            fprintf('项目         | 原始情况 | DER接入后 |   变化量\n');
            fprintf(fid_out, '项目         | 原始情况 | DER接入后 |   变化量\n');
            fprintf('----------------------------------------------------\n');
            fprintf(fid_out, '----------------------------------------------------\n');
            fprintf('有功损耗(MW) | %10.4f | %11.4f | %+10.4f\n', results_base.total_P_loss, results.total_P_loss, results.total_P_loss - results_base.total_P_loss);
            fprintf(fid_out, '有功损耗(MW) | %10.4f | %11.4f | %+10.4f\n', results_base.total_P_loss, results.total_P_loss, results.total_P_loss - results_base.total_P_loss);
            fprintf('无功损耗(MVar)| %10.4f | %11.4f | %+10.4f\n', results_base.total_Q_loss, results.total_Q_loss, results.total_Q_loss - results_base.total_Q_loss);
            fprintf(fid_out, '无功损耗(MVar)| %10.4f | %11.4f | %+10.4f\n', results_base.total_Q_loss, results.total_Q_loss, results.total_Q_loss - results_base.total_Q_loss);

            fprintf('\n对比分析完成。\n');
        end

        if fid_out ~= -1, fclose(fid_out); end
        fprintf('\n潮流计算完成。结果已保存至 %s。\n', output_full_path);

    catch ME
        if fid_out ~= -1, fclose(fid_out); end
        fprintf(2, '\n发生错误: %s\n', ME.message);
        fprintf(2, '错误详情: 在文件 %s 的第 %d 行。\n', ME.stack(1).file, ME.stack(1).line);
    end
end
