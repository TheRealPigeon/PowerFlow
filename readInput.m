% readInput.m
% 读取input.txt文件并解析数据 (兼容新旧格式)
%
% 功能:
%   - 打开并逐行读取指定的输入文件。
%   - 自动识别文件格式是包含DER（5个控制参数）还是不含DER（4个控制参数）。
%   - 解析控制参数、节点数据、线路数据、变压器数据和（可选的）DER数据。
%   - 执行严格的数据完整性校验，确保读取的数据与声明的数量一致。
%
% 输出:
%   - control_params: 包含5个元素的控制参数向量 [n_nodes, n_lines, n_transformers, epsilon, n_ders]。
%   - node_data_raw: 包含原始节点数据的元胞数组。
%   - line_data_raw: 包含原始线路数据的元胞数组。
%   - transformer_data_raw: 包含原始变压器数据的元胞数组。
%   - der_data_raw: 包含原始DER数据的元胞数组 (如果不存在，则为空)。

function [control_params, node_data_raw, line_data_raw, transformer_data_raw, der_data_raw] = readInput(filename)

    % 以只读模式('r')打开文件，并指定编码为UTF-8以支持中文路径或注释
    fid = fopen(filename, 'r', 'n', 'UTF-8');
    if fid == -1
        error('无法打开输入文件: %s', filename);
    end

    % 初始化所有输出变量
    control_params = [];
    node_data_raw = {};
    line_data_raw = {};
    transformer_data_raw = {};
    der_data_raw = {}; % 即使没有DER，也初始化为空元胞数组，保证函数输出的一致性

    line_count = 0;
    n_nodes = -1;
    n_lines = -1;
    n_transformers = -1;
    n_ders = 0; % 关键修改: 默认DER数量为0，这是实现向后兼容的基础

    % 循环读取文件的每一行，直到文件末尾
    while ~feof(fid)
        tline = fgetl(fid);
        line_count = line_count + 1;
        
        % 跳过空行或以'#'开头的注释行
        if isempty(tline) || startsWith(strtrim(tline), '#')
            continue;
        end
        
        % 清理行数据：将逗号替换为空格，便于统一处理
        tline_cleaned = strrep(tline, ',', ' ');
        % 将字符串分割并转换为双精度数字数组，同时去除NaN（由非数字字符产生）
        data_raw = str2double(strsplit(tline_cleaned));
        data = data_raw(~isnan(data_raw));
        
        % 如果行为空或无效，则跳过
        if isempty(data)
            continue;
        end

        % 读取文件的第一段有效数据作为控制参数
        if isempty(control_params)
            % 关键修改: 兼容4个或5个控制参数
            if length(data) == 4 % 检测到旧格式 (无DER)
                control_params = [data, 0]; % 自动在末尾补上第5个参数(n_ders=0)
                n_ders = 0;
            elseif length(data) == 5 % 检测到新格式 (有DER)
                control_params = data;
                n_ders = control_params(5);
            else
                % 如果参数数量不是4或5，则文件格式错误
                error('输入文件第一行控制参数格式错误 (预期4个或5个，实际 %d)', length(data));
            end
            
            % 解析共同的参数
            n_nodes = control_params(1);
            n_lines = control_params(2);
            n_transformers = control_params(3);
            
        % 根据已读取的数据块和声明的数量，决定当前数据属于哪一类
        elseif length(node_data_raw) < n_nodes
            node_data_raw{end+1} = data;
        elseif length(line_data_raw) < n_lines
            line_data_raw{end+1} = data;
        elseif length(transformer_data_raw) < n_transformers
            transformer_data_raw{end+1} = data;
        % 仅当声明的DER数量 > 0 时，才尝试读取DER数据块
        elseif n_ders > 0 && length(der_data_raw) < n_ders
            der_data_raw{end+1} = data;
        else
            % 如果所有数据块都已读完，但文件还有多余数据，则发出警告
            warning('输入文件在第 %d 行包含多余数据或格式错误。', line_count);
        end
    end
    
    fclose(fid);
    
    % --- 数据完整性最终校验 ---
    % 这一步至关重要，能防止因输入文件不完整或格式错误导致的后续计算失败
    if isempty(control_params)
        error('输入文件错误: 未能读取到任何控制参数。');
    end
    if length(node_data_raw) ~= n_nodes
        error('输入文件错误: 预期的节点数 (%d) 与实际读取数 (%d) 不匹配。', n_nodes, length(node_data_raw));
    end
    if length(line_data_raw) ~= n_lines
        error('输入文件错误: 预期的线路数 (%d) 与实际读取数 (%d) 不匹配。', n_lines, length(line_data_raw));
    end
    if length(transformer_data_raw) ~= n_transformers
        error('输入文件错误: 预期的变压器数 (%d) 与实际读取数 (%d) 不匹配。', n_transformers, length(transformer_data_raw));
    end
    if length(der_data_raw) ~= n_ders
        error('输入文件错误: 预期的DER数 (%d) 与实际读取数 (%d) 不匹配。', n_ders, length(der_data_raw));
    end
end
