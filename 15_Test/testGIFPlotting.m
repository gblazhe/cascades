function tests = testGIFPlotting
% Keep cascade animation frames separate from existing probability plots.
% 30.10.2026 B.Gjorgiev (assisted by Codex, Astra 6.0)
    tests = functiontests(localfunctions);
end

function setupOnce(t)
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    addTeardown(t,@() path(oldPath));
    addpath(genpath(fullfile(root,'13_Display_results')));
    scratch = tempname; mkdir(scratch);
    addTeardown(t,@() rmdir(scratch,'s'));
    t.TestData.scratch = scratch;
end

function testAnimationDoesNotModifyCurrentProbabilityPlot(t)
    curveFigure = figure('Visible','off');
    addTeardown(t,@() close(curveFigure));
    ax = axes('Parent',curveFigure);
    curve = loglog(ax,[1 10 100],[1 .5 .1],'s-');
    hold(ax,'on'); grid(ax,'on');
    xlabel(ax,'DNS [MW] (total)'); ylabel(ax,'Exceedance probability');
    curveLegend = legend(ax,curve,'Simulation results');
    drawnow;
    xLimits = ax.XLim; yLimits = ax.YLim;
    xTicks = ax.XTick; yTicks = ax.YTick;

    gifFigure = figure('Visible','off','Position',[100 100 400 300]);
    addTeardown(t,@() close(gifFigure));
    % Signed map coordinates are valid, but cause warnings on a log axis.
    data.branch = zeros(2,13);
    data.branch(:,1:2) = [1 2;2 3]; data.branch(:,11) = 1;
    coordinates = [1 -2 1;2 -1 2;3 1 3];
    stages.outStage = {1,2}; stages.dnsStage = {0,10};

    for animation = 1:2
        % Another plot can be current when a hidden GIF figure is rendered.
        set(groot,'CurrentFigure',curveFigure);
        filename = fullfile(t.TestData.scratch,sprintf('cascade%d.gif',animation));
        verifyWarningFree(t,@() createGIF(data,stages,coordinates,gifFigure,filename));
        verifyEqual(t,ax.Children,curve);
        verifyEqual(t,curve.XData,[1 10 100]);
        verifyEqual(t,curve.YData,[1 .5 .1]);
        verifyEqual(t,ax.XScale,'log'); verifyEqual(t,ax.YScale,'log');
        verifyEqual(t,ax.XLim,xLimits); verifyEqual(t,ax.YLim,yLimits);
        verifyEqual(t,ax.XTick,xTicks); verifyEqual(t,ax.YTick,yTicks);
        verifyEqual(t,ax.XLabel.String,'DNS [MW] (total)');
        verifyEqual(t,ax.YLabel.String,'Exceedance probability');
        verifyEqual(t,curveLegend.String,{'Simulation results'});
        verifyEqual(t,char(gifFigure.Visible),'off');

        gifAxes = findall(gifFigure,'Type','axes');
        assertEqual(t,numel(gifAxes),1);
        verifyEqual(t,gifAxes.XScale,'linear');
        verifyEqual(t,gifAxes.YScale,'linear');
        assertEqual(t,numel(gifAxes.Children),1);
        verifyClass(t,gifAxes.Children,'matlab.graphics.chart.primitive.GraphPlot');
        verifyEqual(t,gifAxes.Children.XData,coordinates(:,2)');
        verifyEqual(t,gifAxes.Children.YData,coordinates(:,3)');
        info = imfinfo(filename);
        verifyEqual(t,numel(info),2);
        verifyEqual(t,[info.Width],repmat(info(1).Width,1,2));
        verifyEqual(t,[info.Height],repmat(info(1).Height,1,2));
        [first,map1] = imread(filename,1); [last,map2] = imread(filename,2);
        verifyFalse(t,isequal(ind2rgb(first,map1),ind2rgb(last,map2)));
    end
end
