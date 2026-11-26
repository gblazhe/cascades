function [gen, cancelUp, cancelDown] = updateReserveState(gen, previousPg)
% UPDATERESERVESTATE Track activation and genuine withdrawal per generator.
% Reversal withdraws un-procured response, then tertiary, then secondary.
% Only withdrawn procurement is released; passing a stage never resets it.
% With one argument, initialize missing state and report reversible response.
% Columns travel with generators through island extraction and MATPOWER.

%% History of changes/modifications/upgrades
% 15.11.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)

    %% Initialize
    [~,PG,~,~,~,~,~,GEN_STATUS,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~,~, ...
        R1_POS,R1_NEG,R2_POS,R2_NEG] = idxGen;
    reserveColumns = [R1_POS R1_NEG;R2_POS R2_NEG];
    [ACTIVE, PEAK] = idxControlState;

    %% Update each generator's reserve activation from its change in output
    if size(gen,2) < PEAK(end)
        gen(:,end+1:PEAK(end)) = zeros(size(gen,1),PEAK(end)-size(gen,2));
    end
    if nargin > 1
        change = gen(:,PG)-previousPg;
        for direction = [1 -1]
            movement = max(direction*change,0);
            % Undo existing response before buying into the other direction.
            for product = 3:-1:1
                released = min(movement,max(-direction*gen(:,ACTIVE(product)),0));
                gen(:,ACTIVE(product)) = gen(:,ACTIVE(product))+direction*released;
                movement = movement-released;
                if product < 3
                    column = reserveColumns(product,1+(direction>0));
                    gen(:,column) = gen(:,column)+released;
                end
            end
            % Use secondary reserve first, then tertiary. Any remaining response is unprocured.
            for product = 1:2
                column = reserveColumns(product,1+(direction<0));
                activated = min(movement,max(gen(:,column),0));
                gen(:,column) = max(gen(:,column)-activated,0);
                gen(:,ACTIVE(product)) = gen(:,ACTIVE(product))+direction*activated;
                movement = movement-activated;
            end
            gen(:,ACTIVE(3)) = gen(:,ACTIVE(3))+direction*movement;
        end
        active = gen(:,ACTIVE);
        gen(:,PEAK) = max(gen(:,PEAK), ...
            [max(active(:,1),0),max(-active(:,1),0), ...
             max(active(:,2),0),max(-active(:,2),0)]);
    end
    offline = gen(:,GEN_STATUS)<=0;
    gen(offline,reserveColumns(:)) = 0;
    gen(offline,ACTIVE) = 0;
    % Withdrawing a downward response provides upward MW, and vice versa.
    net = sum(gen(:,ACTIVE),2);
    cancelUp = max(-net,0);
    cancelDown = max(net,0);
end
