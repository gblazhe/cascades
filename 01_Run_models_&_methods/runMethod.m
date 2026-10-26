function [ meResults ] = runMethod( data, cp, cfsResults )
% RUNMETHODS is executing the selected method, i.e. power system expansion 
% planning (EP), CFS model calibration (MC), and power system vulnerability (SV) analyses .

% Inputs:
% data          a data structure containing all of the power system data
% cp            a data structure containing all of the control parameters
% cfsResPop     a data structure containing the CFS results from the initial run of the CFS model

% Outputs:      
% meResPop      a data structure containing all relevant results obtained with the selected method

%% History of changes/modifications/upgrades
% When              % Who               % What
% 00.03.2019        B.Gjorgiev          Created
% 25.10.2026        B.Gjorgiev          Checked method input DNS mode (assisted by Codex, Astra 6.0)

    %% Initialize
    cp = checkDNSReference(cp);
    
    if cp.selMethod
        % Set timer
        strMet = tic;
        
        %% Select method
        switch cp.selMethod
            % Expansion planning (EP)
            case 1 
                method  = @runEP;
                fitFun  = @fitFunEP;
                randPop = @randPopEP;
                
                str1 = 'The execution of the TS Expansion Planning model begins... ';
                str2 = 'The execution of the TS Expansion Planning model ended in ';
            
            % Model calibration (MC)
            case 2
                method  = @runMC;
                fitFun  = @fitFunMC;
                randPop = @randPopMC;

                str1 = 'The execution of the model calibration begins... ';
                str2 = 'The execution of the model calibration ended in ';
                
            % Power system vulnerability method (SV)
            case 3
                method  = @runSV;
                fitFun  = @fitFunSV;
                randPop = @randPopSV;

                str1 = ['The search for the ',num2str(cp.searCon),' contingencies resulting in the highest DNS is running...'];
                str2 = ['The search for the ',num2str(cp.searCon),' contingencies resulting in the highest DNS ended in '];
        end
        
        %% Run the selected method
        disp(' '); disp(str1)
        [ meResults ] = method( data, cp, cfsResults, fitFun, randPop );
        meResults.dnsMode = dnsMode(cp);
        disp(' '); disp([str2, num2str(toc(strMet)), ' (s).'])
        
    else
        %% No method selected
        
        % Assign empty array for the method results
        meResults = []; 
        
        % Check run type and display notification
        if isfield(cp, 'runType') && cp.runType == 1
            disp(' ')
            disp('A method is not selected (cp.selMethod), thus no method is executed!')
        else
            % Assign to expansion plan an empty array
            meResults.showBran = [];
        end
        
    end
end

