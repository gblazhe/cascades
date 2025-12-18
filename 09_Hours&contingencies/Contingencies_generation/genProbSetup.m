function [ gfpSize, gdpSize, gfpSizeType, gdpSizeType, genSizes, genDerCdf, genDerStates, genTypes ] = genProbSetup(failGenParams, contGenSel)
% genProbSetup is assigning the generator failure probability parameters.
    if contGenSel == 0 || contGenSel == 1
        gfpSize      = [];        % generator failure probability per size
        gdpSize      = [];        % generator derated probability per size
        gfpSizeType  = [];        % generator failure probability per size and type
        gdpSizeType  = [];        % generator derated probability per size and type
        genSizes     = [];        % generator size range
        genDerCdf    = [];        % cdf of generator derated states
        genDerStates = [];        % the power level of the generator that corresponds to each cdf value
        genTypes     = [];        % the generator types/technologies
    elseif contGenSel == 2
        gfpSize      = failGenParams.failProbBySize;
        gdpSize      = failGenParams.derProbBySize;
        gfpSizeType  = [];
        gdpSizeType  = [];
        genSizes     = failGenParams.genSizes;
        genDerCdf    = failGenParams.derPDF;
        genDerStates = failGenParams.derStates;
        genTypes     = [];
    elseif contGenSel == 3
        gfpSize      = failGenParams.failProbBySize;
        gdpSize      = failGenParams.derProbBySize;
        gfpSizeType  = failGenParams.failProbBySizeType;
        gdpSizeType  = failGenParams.derProbBySizeType;
        genSizes     = failGenParams.genSizes;
        genDerCdf    = failGenParams.derPDF;
        genDerStates = failGenParams.derStates;
        genTypes     = failGenParams.genTypes;
    end
end

