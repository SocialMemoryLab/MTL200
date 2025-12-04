%% Compute resting-state correlations between ROIs of MTL subregions and individual networks 

studyDir = '/mnt/sml_share/HCP/derivatives'; 

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects(1:end)';

searchNames{1} = {'DNA','DNB','LANG','FPNA','FPNB','SALPMN','CGOP',... 
    'dATNA','dATNB','PMPPr','SMOTA','SMOTB','AUD','VISC','VISP'};
searchNames{2} = {'LTP','LPRC','LERC','LPHC','RTP','RPRC','RERC','RPHC'};

nROIs = sum(length(searchNames{1})+length(searchNames{2}));
inputDesc = 'fixdenoised';
outputPath = [studyDir '/fpp/group/atlasMTL/space-fsLR_den-32k_desc-DU15NET_PriorRestROICorrUpdated.mat'];
corrMat = zeros(nROIs,nROIs,length(subjects));
missingSubs = [];
netMat = [];  
roiMat = [];  
roiAvgMat = [];

subsToDelete = false(size(subjects));

 for s = 1:length(subjects)
    subjID = subjects{s};
    subjDir = fullfile(studyDir, 'fpp', ['sub-' subjID]);
    funcDir = fullfile(subjDir, 'func');
    fileType = '*task-rest_run*'; 
    fileList = dir(fullfile(funcDir, fileType));
    numFile = numel(fileList);

    % if fewer than 4 runs, record it
    if numFile == 0
        subsToDelete(s) = true;
    end
 end 

subjects(subsToDelete) = [];

for s=1:length(subjects)    
%   Define paths
    subjID = subjects{s};
    netDir = [studyDir '/fpp/sub-' subjID '/anat/DU15NETmasks'];
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    funcDir = [studyDir '/fpp/sub-' subjID '/func'];
    
    % Compute nRuns
    fileType = '*rest_run-*'; 
    fileList = dir(fullfile(funcDir, fileType));
    nRuns = length(fileList);
    %disp({nRuns subjID});

    numFiles = {};

    if exist(netDir,"dir")
        for n=1:length(searchNames{1})  % Number of regions
            netPath = [netDir '/sub-' subjID '_space-individual_den-32k_desc-DU15NET' searchNames{1}{n} '_mask.dscalar.nii'];
            netMat(:, n) = fpp.util.readDataMatrix(netPath);

            % Code to determine indices of coordinates within a 64,984-size CIFTI
            % that lie within cortex (outside of the medial wall)
            % [~,hdr] = fpp.util.readDataMatrix(netPath);
            % cortexInd = [hdr.diminfo{1}.models{1}.vertlist+1 hdr.diminfo{1}.models{2}.vertlist+hdr.diminfo{1}.models{1}.numvert+1]';
            % netMat(:, n) = fpp.util.readDataMatrix(netPath);
        end
        try
            for r=1:length(searchNames{2})
                roiPath = [roiDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' searchNames{2}{r} '_mask.dscalar.nii'];
                roiMat(:, r) = fpp.util.readDataMatrix(roiPath); 
                roiAvgMat(:,r) = roiMat(:,r)/sum(roiMat(:,r));
            end  
            roiAvgMat = [roiAvgMat;zeros((size(netMat,1)-size(roiAvgMat,1)),size(roiAvgMat,2))];
            concatMat = [netMat, roiAvgMat];
        catch
            disp(['Error reading ROI file for subject ' subjID]);
        end

        for r=1:nRuns
            restPath = [funcDir '/sub-' subjID '_task-rest_run-' fpp.util.numPad(r,2)...
                '_space-fsLR_res-2_den-32k_desc-' inputDesc '_bold.dtseries.nii'];
            
            % Load resting data
            if ~exist(restPath,"file")
                disp(['Rest path does not exist: ' subjID]);
            end 
            restMat = fpp.util.readDataMatrix(restPath);
            restMat = restMat(1:length(netMat(:,1)),:);
  
            % Compute ROI-averaged time series
            roiAvgSeries = restMat(1:length(netMat(:,1)),:)'*concatMat;  % Time point by ROI matrix of time series
            
            % Compute correlations
            corrMat(:,:,s) = corrMat(:,:,s) + corr(roiAvgSeries)/nRuns;
            
            disp(['Computed correlation matrix for ' subjID ', run ' int2str(r)]);
        end
    else
        disp(['Subject ' subjID ' is missing network folder'])
        missingSubs = [missingSubs; subjID];
        continue;
    end 
end
save(outputPath,'corrMat','searchNames');


%Plot
figure;
imagesc(squeeze(mean(corrMat,3)),[-1 1]);
colorbar;
set(gcf,'Color',[1 1 1]);
XlabelNames = [searchNames{1}, searchNames{2}];
YlabelNames = XlabelNames;  
set(gca, 'XTickLabel', XlabelNames, 'YTickLabel', YlabelNames);
xtickangle(80);  
set(gca, 'XTick', 1:length(XlabelNames), 'YTick', 1:length(YlabelNames));
set(gca, 'TickLength', [0.02, 0.02]);
