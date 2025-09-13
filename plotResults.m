% plotResults.m
% 绘制潮流计算结果的可视化图。
%
% 功能:
%   - 创建一个组合图，同时显示所有节点的电压相量和网络的物理拓扑结构。
%   - 电压相量以带箭头的彩色实线从原点引出，直观展示电压幅值和相角。
%   - 网络拓扑以灰色虚线连接各电压相量的末端，展示节点间的物理连接关系。
%   - 自动为不同类型的节点(平衡节点、PQ节点)使用不同颜色，并创建简洁的图例。
%   - 智能调整节点ID标签的位置，以增强可读性。

function plotResults(nodes, branches)

    num_nodes = length(nodes);
    num_branches = length(branches);

    % --- 1. 创建图窗 ---
    figure('Name', '节点电压相量与网络拓扑图', 'Position', [100, 100, 900, 700]);
    hold on;
    grid on;
    box on;

    % --- 2. 绘制网络拓扑连接线 (作为背景) ---
    % 使用灰色虚线连接电压相量的末端，代表物理连接，不代表任何电气向量。
    % 首先绘制这些线，确保它们位于相量箭头的下层。
    for k = 1:num_branches
        from_node_idx = branches(k).from_idx;
        to_node_idx = branches(k).to_idx;
        
        V_from_complex = nodes(from_node_idx).U * exp(1i * nodes(from_node_idx).theta_rad);
        V_to_complex = nodes(to_node_idx).U * exp(1i * nodes(to_node_idx).theta_rad);
        
        % 绘制连接线：使用灰色虚线，使其在视觉上是次要信息
        plot([real(V_from_complex), real(V_to_complex)], ...
             [imag(V_from_complex), imag(V_to_complex)], ':', ... % 虚线
             'Color', [0.6 0.6 0.6], 'LineWidth', 1.0, 'HandleVisibility', 'off');
    end


    % --- 3. 绘制节点电压相量和标签 ---
    % 初始化图例句柄和名称，以避免重复添加
    legend_handles = [];
    legend_names = {};

    for k = 1:num_nodes
        V_complex = nodes(k).U * exp(1i * nodes(k).theta_rad);
        
        % 根据节点类型设置颜色和图例名称
        if strcmp(nodes(k).type, 'Slack')
            node_color = [0, 0.4470, 0.7410]; % 'b' - 蓝色
            current_legend_name = '平衡节点电压';
        else
            node_color = [0.8500, 0.3250, 0.0980]; % 'r' - 红色
            current_legend_name = 'PQ节点电压';
        end

        % 使用 quiver 从原点(0,0)绘制带箭头的电压相量
        % 第5个参数为0，表示不进行自动缩放，保持向量的真实长度
        h_phasor = quiver(0, 0, real(V_complex), imag(V_complex), 0, ...
                               'LineWidth', 2.0, 'MaxHeadSize', 0.04, ...
                               'Color', node_color);
        
        % --- 智能添加图例条目 (每种类型只添加一次) ---
        if ~ismember(current_legend_name, legend_names)
            legend_handles(end+1) = h_phasor;
            legend_names{end+1} = current_legend_name;
        end
        % --- 图例添加结束 ---

        % --- 智能标注节点ID ---
        % 在相量末端附近标注节点ID，并自动调整位置以避免遮挡箭头
        text_offset = 0.03 * nodes(k).U; % 偏移量与电压幅值成正比
        
        angle_deg = rad2deg(angle(V_complex));
        if angle_deg < 0, angle_deg = angle_deg + 360; end % 转换为 0-360 度

        % 根据角度决定文本对齐方式
        if angle_deg > 20 && angle_deg < 160 % 上半圆
            v_align = 'bottom';
        elseif angle_deg > 200 && angle_deg < 340 % 下半圆
            v_align = 'top';
        else % 接近水平
            v_align = 'middle';
        end
        
        if angle_deg > 100 && angle_deg < 260 % 左半圆
            h_align = 'right';
            text_x_pos = real(V_complex) - text_offset;
        else % 右半圆
            h_align = 'left';
            text_x_pos = real(V_complex) + text_offset;
        end

        text(text_x_pos, imag(V_complex), sprintf('%d', nodes(k).id), ...
             'VerticalAlignment', v_align, 'HorizontalAlignment', h_align, ...
             'FontSize', 10, 'FontWeight', 'bold', 'Color', 'k');
    end

    % --- 4. 设置图表属性 ---
    title('节点电压相量与网络拓扑图', 'FontSize', 16, 'FontWeight', 'bold');
    xlabel('电压实部 (kV)', 'FontSize', 12);
    ylabel('电压虚部 (kV)', 'FontSize', 12);

    % 添加一个拓扑连线的说明到图例中
    h_topo = plot(NaN,NaN, ':', 'Color', [0.6 0.6 0.6], 'LineWidth', 1.0); % 创建一个不可见的线用作图例
    legend_handles(end+1) = h_topo;
    legend_names{end+1} = '网络拓扑连接';
    
    legend(legend_handles, legend_names, 'Location', 'bestoutside', 'FontSize', 10);
    
    axis equal; % 强制x,y轴等比例，确保相量角度和长度不失真
    zoom on;    % 允许用户交互式缩放
    
    hold off;
end
