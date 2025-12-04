
% Function to compute CIFTI-based resting-state functional connectivity map
% from a seed ROI input.
%
% Arguments:
% - seedPath (string): path to seed ROI CIFTI file

function atlasMTLRestSurfConn(seedPath)

studyDir = '/mnt/sml_share/HCP/derivatives'; 
spaceStr = '_space-fsLR_res-2_den-32k';
inputDesc = 'fixdenoised';
subjID = fpp.bids.checkNameValue(seedPath,'sub');
seedDesc = fpp.bids.checkNameValue(seedPath,'desc');
seedDen = fpp.bids.checkNameValue(seedPath,'den');

if ~strcmp(seedDen,'32k'), error('Seed must be defined in 32k fsLR space.'); end

% Define paths
subjDir = [studyDir '/fpp/sub-' subjID];
funcDir = [subjDir '/func'];

% Compute nRuns
fileType = '*rest_run-*'; 
fileList = dir(fullfile(funcDir, fileType));
nRuns = length(fileList);

% Load seed
seedMat = fpp.util.readDataMatrix(seedPath);

missingFiles = {};

% Loop across runs, compute correlations
try
    for r=1:nRuns
        % Load data
        restPath = [funcDir '/sub-' subjID '_task-rest_run-' fpp.util.numPad(r,2)...
            spaceStr '_desc-' inputDesc '_bold.dtseries.nii'];
        [restMat,hdr] = fpp.util.readDataMatrix(restPath);
        
        % If seed doesn't have subcortical CIFTI components, zero-pad
        if r==1 && size(restMat,1)>size(seedMat,1)
            seedMat = [seedMat; zeros(size(restMat,1)-size(seedMat,1),1)];
        end
        
        % Define outlier volumes
        outlierPath = fpp.bids.changeName(restPath,{'space','res','den','desc'},{'','','',''},'outliers','.tsv');
        restMat = fpp.util.readDataMatrix(restPath);
        if exist(outlierPath, 'file')
            [outlierInd,nVols] = fpp.util.readOutlierTSV(outlierPath);
            goodInd = setdiff(1:nVols,outlierInd);
            nTpts = length(goodInd);
            restMat = zscore(restMat(:,goodInd),0,2)/sqrt(nTpts-1); % Mean zero, norm 1
        else
            % [~, nVols] = size(restMat,1);
            nTpts = size(restMat,2);
            restMat = zscore(restMat,0,2)/sqrt(nTpts-1); % Mean zero, norm 1
        end
    
        % Load resting data, concatenate with prior runs
        
        seedSeries = zscore(mean(restMat(seedMat==1,:)))/sqrt(nTpts-1);
        corrMat(:,r) = restMat*seedSeries';
    end
    
    % Average correlations across runs
    corrMat = mean(corrMat,2);
    
    % Write output
    outputDir = [funcDir '/sub-' subjID '_task-rest' spaceStr '_funcconn'];
    if ~exist(outputDir,'dir'), mkdir(outputDir); end
    outputPath = [outputDir '/sub-' subjID '_task-rest' spaceStr '_desc-' inputDesc...
        'Seed' seedDesc '_rstat.dscalar.nii'];
    fpp.util.writeDataMatrix(corrMat,hdr,outputPath); 

catch
    missingFiles{end+1} = {subjID};
    fprintf('Error: File not found for Subject: %s\n', subjID); 
end
