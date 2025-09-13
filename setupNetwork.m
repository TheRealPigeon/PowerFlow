% setupNetwork.m
% 根据读取的数据构建网络拓扑结构。
%
% 功能:
%   1. 初始化节点和支路的数据结构。
%   2. 将DER（分布式电源）的出力以“负负荷”形式计入节点。
%   3. 使用广度优先搜索(BFS)算法建立网络的父子拓扑关系和层级。
%   4. 为前推回代法生成支路的回代和前推遍历顺序。
%   5. 包含大量错误检查，确保网络拓扑的完整性和正确性。
%
% 输出:
%   - nodes: 包含完整拓扑信息的节点结构体数组。
%   - branches: 包含所有参数的支路结构体数组。
%   - branch_order_backward: 用于回代过程的支路索引顺序。
%   - branch_order_forward: 用于前推过程的支路索引顺序。

function [nodes, branches, branch_order_backward, branch_order_forward] = setupNetwork(n_nodes, n_lines, n_transformers, node_data_raw, line_data_raw, transformer_data_raw, der_data_raw)
    
    % --- 1. 初始化节点结构体 ---
    % 定义节点结构，增加字段以区分“总负荷”和计入DER后的“净负荷”
    nodes = struct('id', {}, 'P_load', {}, 'Q_load', {}, 'U', {}, 'theta_rad', {}, ...
                   'P_load_gross', {}, 'Q_load_gross', {}, 'P_gen_der', {}, 'Q_gen_der', {}, ...
                   'type', {}, 'parent_idx', {}, 'children_idx', {}, 'level', {});

    for k = 1:n_nodes
        data = node_data_raw{k};
        nodes(k).id = data(1);
        
        % P_load_gross / Q_load_gross 存储的是原始负荷 (Gross Load)
        nodes(k).P_load_gross = data(2); 
        nodes(k).Q_load_gross = data(3);
        
        % 初始化DER注入功率为0
        nodes(k).P_gen_der = 0;
        nodes(k).Q_gen_der = 0;
        
        % P_load / Q_load 将作为潮流计算中使用的“净负荷” (Net Load)
        % 初始状态下，净负荷等于总负荷
        nodes(k).P_load = data(2); 
        nodes(k).Q_load = data(3);
        
        nodes(k).U = data(4); % 电压幅值 (kV)
        nodes(k).theta_rad = deg2rad(data(5)); % 电压相角 (弧度)
        nodes(k).type = 'PQ'; % 默认为PQ节点
        nodes(k).parent_idx = 0; % 初始化父节点索引为0 (无效索引)
        nodes(k).children_idx = []; % 初始化子节点列表为空
        nodes(k).level = -1; % 初始化层级为-1 (表示未访问)
    end
    
    % 将系统中的第一个节点强制设置为平衡节点 (Slack Bus)
    if n_nodes >= 1
        nodes(1).type = 'Slack';
    else
        error('setupNetwork:NoNodes', '错误：系统中没有任何节点数据。');
    end
    
    % --- 2. 处理DER数据，更新节点的净负荷 ---
    % 如果存在DER数据，则将其计入对应节点
    if ~isempty(der_data_raw)
        for k_der = 1:length(der_data_raw)
            der_info = der_data_raw{k_der};
            der_node_id = der_info(1);
            der_P_gen = der_info(2); % DER有功出力 (MW)
            der_Q_gen = der_info(3); % DER无功出力 (MVar)
            
            % 查找DER接入的节点索引
            node_idx = find([nodes.id] == der_node_id, 1);
            if isempty(node_idx)
                warning('DER数据警告：ID为 %d 的接入节点不存在，该DER将被忽略。', der_node_id);
                continue;
            end
            
            % 累加DER出力信息到节点
            nodes(node_idx).P_gen_der = nodes(node_idx).P_gen_der + der_P_gen;
            nodes(node_idx).Q_gen_der = nodes(node_idx).Q_gen_der + der_Q_gen;
            
            % 更新节点的净负荷（负负荷法：净负荷 = 总负荷 - DER发电）
            nodes(node_idx).P_load = nodes(node_idx).P_load - der_P_gen;
            nodes(node_idx).Q_load = nodes(node_idx).Q_load - der_Q_gen;
        end
    end

    % --- 3. 初始化支路结构体数组 ---
    branches = struct('from_idx', {}, 'to_idx', {}, 'R', {}, 'X', {}, 'B_L_half', {}, ...
                      'is_transformer', {}, 'k_ratio', {}, 'P0', {}, 'Q0', {}, ...
                      'P_flow_fwd', {}, 'Q_flow_fwd', {}, 'P_flow_bwd', {}, 'Q_flow_bwd', {}, ...
                      'P_loss', {}, 'Q_loss', {});

    br_count = 0;
    % 添加线路数据到支路数组
    for k = 1:n_lines
        data = line_data_raw{k};
        br_count = br_count + 1;
        
        from_node_id = data(1); to_node_id = data(2);
        from_idx = find([nodes.id] == from_node_id, 1);
        to_idx = find([nodes.id] == to_node_id, 1);
        
        if isempty(from_idx) || isempty(to_idx)
            error('线路 %d-%d 连接的节点不存在。', from_node_id, to_node_id);
        end
        
        branches(br_count).from_idx = from_idx;
        branches(br_count).to_idx = to_idx;
        branches(br_count).R = data(3); % 线路电阻 (Ohm)
        branches(br_count).X = data(4); % 线路电抗 (Ohm)
        branches(br_count).B_L_half = data(5); % 线路对地电纳的一半 (S)
        branches(br_count).is_transformer = false; % 标记为非变压器
        branches(br_count).k_ratio = 1.0; % 线路的等效变比为1
        branches(br_count).P0 = 0; % 线路无空载损耗
        branches(br_count).Q0 = 0;
    end

    % 添加变压器数据到支路数组
    for k = 1:n_transformers
        data = transformer_data_raw{k};
        br_count = br_count + 1;
        
        from_node_id = data(1); to_node_id = data(2);
        from_idx = find([nodes.id] == from_node_id, 1);
        to_idx = find([nodes.id] == to_node_id, 1);

        if isempty(from_idx) || isempty(to_idx)
            error('变压器 %d-%d 连接的节点不存在。', from_node_id, to_node_id);
        end

        branches(br_count).from_idx = from_idx;
        branches(br_count).to_idx = to_idx;
        branches(br_count).R = data(3); % 变压器等效电阻 (Ohm)
        branches(br_count).X = data(4); % 变压器等效电抗 (Ohm)
        branches(br_count).B_L_half = 0; % 变压器不考虑对地电纳
        branches(br_count).is_transformer = true; % 标记为变压器
        branches(br_count).k_ratio = data(7); % 变比 (高压侧/低压侧)
        branches(br_count).P0 = data(5); % 空载有功损耗 (MW)
        branches(br_count).Q0 = data(6); % 空载无功损耗 (MVar)
    end

    % --- 4. 构建网络拓扑 (父子关系和层级) ---
    % 假设是辐射状网络，从平衡节点开始进行广度优先搜索 (BFS)
    slack_node_idx = find(strcmp({nodes.type}, 'Slack'), 1);
    if isempty(slack_node_idx)
        error('setupNetwork:NoSlackNode', '拓扑错误：网络中未找到平衡节点。'); 
    end

    queue = [slack_node_idx]; % 初始化队列，放入平衡节点索引
    nodes(slack_node_idx).level = 0; % 平衡节点层级为0
    visited_nodes = false(1, n_nodes); % 创建一个访问标记数组
    visited_nodes(slack_node_idx) = true;

    head = 1;
    while head <= length(queue)
        current_node_idx = queue(head);
        head = head + 1;

        % 遍历所有支路，寻找与当前节点相连的未访问子节点
        for b = 1:length(branches)
            % Case 1: 当前节点是支路始端 (from_idx)
            if branches(b).from_idx == current_node_idx
                child_node_idx = branches(b).to_idx;
                if ~visited_nodes(child_node_idx) % 如果子节点未被访问
                    visited_nodes(child_node_idx) = true;
                    nodes(child_node_idx).parent_idx = current_node_idx;
                    nodes(current_node_idx).children_idx = [nodes(current_node_idx).children_idx, child_node_idx];
                    nodes(child_node_idx).level = nodes(current_node_idx).level + 1;
                    queue = [queue, child_node_idx];
                end
            % Case 2: 当前节点是支路末端 (to_idx), 这通常意味着输入文件定义了反向支路
            % 为保证辐射状结构，需将支路方向调整为从父到子
            elseif branches(b).to_idx == current_node_idx
                child_node_idx = branches(b).from_idx;
                if ~visited_nodes(child_node_idx)
                    visited_nodes(child_node_idx) = true;
                    % 建立父子关系
                    nodes(child_node_idx).parent_idx = current_node_idx;
                    nodes(current_node_idx).children_idx = [nodes(current_node_idx).children_idx, child_node_idx];
                    nodes(child_node_idx).level = nodes(current_node_idx).level + 1;
                    queue = [queue, child_node_idx];
                    
                    % 关键：规范化支路方向，确保 from_idx 是父节点，to_idx 是子节点
                    branches(b).from_idx = current_node_idx;
                    branches(b).to_idx = child_node_idx;
                end
            end
        end
    end

    % 检查所有节点是否都被访问，以发现孤岛或环路
    if any([nodes.level] == -1)
        unconnected_nodes = find([nodes.level] == -1);
        unconnected_ids = [nodes(unconnected_nodes).id];
        warning('setupNetwork:UnconnectedNodes', ...
            '网络中存在孤立节点或环路！未连接的节点ID: %s。潮流计算可能不适用于非辐射状网络。', num2str(unconnected_ids));
    end

    % --- 5. 确定支路遍历顺序 (回代和前推) ---
    if isempty(branches)
        branch_order_backward = [];
        branch_order_forward = [];
        return; 
    end

    % 获取所有节点索引和层级
    all_node_indices = 1:n_nodes;
    all_levels = [nodes.level];
    
    % 回代顺序：按层级从高到低排序 (从末端到电源)
    [~, sorted_indices_desc] = sort(all_levels, 'descend');
    
    branch_order_backward = [];
    % 遍历按层级降序排列的节点
    for n_idx = sorted_indices_desc
        if nodes(n_idx).parent_idx ~= 0 % 排除没有父节点的平衡节点
            parent_idx = nodes(n_idx).parent_idx;
            % 找到连接该节点与其父节点的支路
            branch_id = find([branches.from_idx] == parent_idx & [branches.to_idx] == n_idx, 1);
            if ~isempty(branch_id)
                branch_order_backward = [branch_order_backward, branch_id];
            else
                % 这个错误通常不应发生，因为上面的拓扑构建已规范化方向
                error('setupNetwork:BranchNotFoundBack', '拓扑错误：回代时无法找到从父节点 %d 到子节点 %d 的支路。', parent_idx, n_idx);
            end
        end
    end
    
    % 前推顺序：回代顺序的逆序即为正确的前推顺序
    branch_order_forward = fliplr(branch_order_backward);

end
