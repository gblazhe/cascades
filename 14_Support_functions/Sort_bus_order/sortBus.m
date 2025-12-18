% Use this function to set consecutive bus numbers in case they are not

% Flags
runFlag = 2;
% 1 for without off element removal
% 2 for with off element removal

% Call the data
mpc = System;

% Call the soting function - without removal
if runFlag == 1
    mpc_new = ext2intMod(mpc);
    % NOTE: this function is modifed from matpower such that it does not remove
    % any of the components (busses, branches, and generators)

% Call the soting function - with removal
else
    mpc_new = ext2int(mpc);
    % NOTE: this function is modifed from matpower such that it does not remove
    % any of the components (busses, branches, and generators)

end