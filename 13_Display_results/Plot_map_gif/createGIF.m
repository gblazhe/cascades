function createGIF( data, ws, coordinates, h, filename )
%CREATEGIF creates a gif by combining multiple figures from the cascading
%stages, created using the plotElGrid.m function.

% Inputs:
% data          data structure containing the power system
% ws            data structure containing the worst cascading stages
% coordinates   [Nbus x 3] a matrix containing the bus number, latitude, and longitude of the power system buses
% h             figure properties
% filename      the path to the folder and the file name under which the gif will be stored

% Outputs:      a gif showing the progression of the cascade in the electrical grid 

%% History of changes/modifications/upgrades
% When              % Who                % What
% 27.06.2018        B. Gjorgiev          Created - based on mathworks suggestions.

%% Initiate
    for i = 1 : length(ws.outStage)
        % Plot the electrical grid
        plotElGrid( data, ws, coordinates, i );

        % Capture the plot as an image 
        frame      = getframe(h); 
        im         = frame2im(frame); 
        [imind,cm] = rgb2ind(im,256);

        % Write to the GIF File 
        if i == 1
            imwrite( imind, cm, filename, 'gif', 'Loopcount', inf, 'DelayTime',1); 
        else 
            imwrite( imind, cm, filename, 'gif', 'WriteMode', 'append', 'DelayTime',1); 
        end 
    end

end

