%% Script to compute inter/intra rater reliability on the subset of the 200 participants 

%% OPTIONAL: Resample hand-drawn ROIs to surface and .7mm volume
studyDir = '/mnt/sml_share/HCP/derivatives'; 

% Define subject list
subjList = dir([studyDir '/ktongInternalTestRetest/completedParcellations/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';
%subjects = {'hcp105115', 'hcp172635', 'hcp182840', 'hcp191437', 'hcp206222', 'hcp285446', 'hcp300719',...
%    'hcp397760', 'hcp579665', 'hcp725751', 'hcp732243'}; 

% Subject BIDS file path regions
hemis = {'L','R'};
surfaces = {'midthickness','white','pial'}; 
segNames = {'handDrawnLTP','handDrawnLPRC','handDrawnLERC', 'handDrawnLPHC', ...
    'handDrawnRTP','handDrawnRPRC', 'handDrawnRERC', 'handDrawnRPHC'}; 
segColors = {[0 114 189],[217 83 25],[237 177 32], [119 172 48], [0 114 189],... 
    [217 83 25], [237 177 32], [119 172 48]};   % Label colors by ROI type
templateSpace = 'individualMTL_res-2';
templateSpaceNew = 'individual_res-2';
regMatPath = '/mnt/sml_share/HCP/S1200AtlasBIDS32k/from-individualMTL_to-individual_mode-image_xfm.mat';

for s=1:length(subjects)
    subjID = subjects{s};
    anatDir = [studyDir '/fpp/sub-' subjID '/anat']; 
    roiDir = [studyDir '/ktong/sub-' subjID '/roi'];
    
    % Define anatomical paths
    surfaceBasePath = [anatDir '/sub-' subjID '_hemi-R_space-individual_den-native_midthickness.surf.gii'];  
    for h=1:2
        for su=1:3
            inputSurfacePaths{h}{su} = fpp.bids.changeName(surfaceBasePath,'hemi',hemis{h},surfaces{su}); 
        end
        surfaceROIPaths{h} = [anatDir '/sub-' subjID '_hemi-' hemis{h}...
            '_space-individual_den-native_desc-cortexAtlas_mask.shape.gii']; 
        surfaceROIFsLRPaths{h} = [anatDir '/sub-' subjID '_hemi-' hemis{h}...                
            '_space-fsLR_den-32k_desc-cortexAtlas_mask.shape.gii'];          
        sphereRegFsLRPaths{h} = [anatDir '/sub-' subjID '_hemi-' hemis{h}...
            '_space-individual_den-native_desc-reg2fsLR_sphere.surf.gii'];
        midthickFsLRPaths{h} = [anatDir '/sub-' subjID '_hemi-' hemis{h}...
            '_space-individual_den-32k_midthickness.surf.gii'];
    end
    inputT1Path = [anatDir '/sub-' subjID '_space-individual_res-p7_desc-preproc_T1w.nii.gz']; 
    
    for r=1:length(segNames)
        inputPath = [roiDir '/sub-' subjID '_space-' templateSpaceNew '_desc-' segNames{r} '_mask.nii.gz'];  
        inputPathMTL = [roiDir '/sub-' subjID '_space-' templateSpace '_desc-' segNames{r} '_mask.nii.gz'];

        % Register individualMTL to individual space
        fpp.fsl.moveImage(inputPathMTL,inputPathMTL,inputPath,regMatPath,'interp','nn');
        
        % Add label text file to volume 
        inputDesc = fpp.bids.checkNameValue(inputPath,'desc');
        tmpLUTPath = fpp.bids.changeName(inputPath,'desc',[inputDesc...
            'tmpVolumeResample21093520813502'],'lut','.txt'); 
        fid = fopen(tmpLUTPath,'w');
        fprintf(fid,'%s\n',segNames{r}); 
        fprintf(fid,'%d %d %d %d %d\n',[1 segColors{r} 255]); 
        fclose(fid);
        fpp.wb.command('volume-label-import',inputPath,tmpLUTPath,inputPath,'-drop-unused-labels');
        
       % Resample to 32k surface
        outputCiftiPath = fpp.bids.changeName(inputPath,{'space','res','den'},...
            {'fsLR',[],'32k'},'dseg','.dlabel.nii');
        fpp.func.surfaceResample(inputPath,inputSurfacePaths,surfaceROIFsLRPaths,outputCiftiPath,...
            'sphereRegFsLRPaths',sphereRegFsLRPaths,'midthickFsLRPaths',midthickFsLRPaths,'isLabel',1);
        
        % Resample to native surface 
        outputCiftiPath = fpp.bids.changeName(inputPath,{'space','res','den'},... 
            {'individual',[],'native'},'dseg','.dlabel.nii');    
        outputGiftiPaths{1} = fpp.bids.changeName(inputPath,{'space','res','den','hemi'},...
            {'individual',[],'native','L'},'dseg','.label.gii');
        outputGiftiPaths{2} = fpp.bids.changeName(inputPath,{'space','res','den','hemi'},...
            {'individual',[],'native','R'},'dseg','.label.gii');
        fpp.func.surfaceResample(inputPath,inputSurfacePaths,surfaceROIPaths,outputCiftiPath,...
            'isLabel',1,'outputGiftiPaths',outputGiftiPaths);
        
        % Resample from native surface to .7mm volume
        outputPath = fpp.bids.changeName(inputPath,'res','p7');
        for h=1:2
            outputVolPaths{h} = fpp.bids.changeName(outputPath,'hemi',hemis{h},[],'.nii.gz');
        end
        for h=1:2
            fpp.wb.command('label-to-volume-mapping',outputGiftiPaths{h},...
                [inputSurfacePaths{h}{1} ' ' inputT1Path],outputVolPaths{h},['-ribbon-constrained '...
                inputSurfacePaths{h}{2} ' ' inputSurfacePaths{h}{3}]);
        end
        fpp.fsl.maths(outputVolPaths{1},['-add ' outputVolPaths{2}],outputPath);
        fpp.wb.command('volume-label-import',outputPath,tmpLUTPath,outputPath,'-drop-unused-labels');
        fpp.util.deleteImageAndJson([outputVolPaths outputGiftiPaths]);
        fpp.util.system(['rm -rf ' tmpLUTPath]);
        
        disp(['Finished ' subjID ' ' segNames{r}]);
    end
end

%% Compute Dice coefficient

studyDir = '/mnt/sml_share/HCP/derivatives'; 

% Define subject list 
subjList = dir([studyDir '/ktongInternalTestRetest/completedParcellations/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects'; 

hemis = {'L','R'};
segNames = {'TP','PRC','ERC','PHC'}; 

% Initialize the matrix to store Dice coefficients
numSubjects = length(subjects);
numSegments = length(segNames);
diceMatrix = zeros(numSegments*2, numSubjects);

missingFiles = {};

for s = 1:length(subjects)
    subjID = subjects{s}; 
    ifaulDir = [studyDir '/ktongInternalTestRetest/completedParcellations/sub-' subjID '/roi'];
    ktongDir = [studyDir '/ktong/sub-' subjID '/roi'];
    for h=1:2 
        for r=1:length(segNames)
        ifaulBWPath = [ifaulDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_dseg.dlabel.nii'];
        ktongBWPath = [ktongDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_dseg.dlabel.nii'];
    
        % Read the data matrices
            try
                ifaulBW = logical(fpp.util.readDataMatrix(ifaulBWPath));
                ktongBW = logical(fpp.util.readDataMatrix(ktongBWPath));
            
                % Compute the Dice coefficient
                similarity = dice(ifaulBW, ktongBW); 
                rowIdx = (h - 1) * numSegments + r;
                diceMatrix(rowIdx, s) = similarity;
                irrscores = [subjects{s}, [hemis{h} segNames{r}], similarity];
            catch
                missingFiles{end+1} = {subjID};
            end
        end 
    end 
end

if ~isempty(missingFiles)
    disp('Subjects with missing files:');
    for i = 1:length(missingFiles)
        fprintf('Subject: %s\n', missingFiles{i}{1});
    end
else
    disp('No missing files found.');
end

% Compute the average Dice coefficient for each segment
averageDice = mean(diceMatrix, 2);

% Display overall similarity scores
for h = 1:2
    for r = 1:numSegments
        rowIdx = (h - 1) * numSegments + r;
        fprintf('Segment: %s-%s, Average Dice Coefficient: %f\n', hemis{h}, segNames{r}, averageDice(rowIdx));
    end
end

% Create bar plot
figure; 
bar(averageDice);
set(gca, 'XTickLabel', segNames); 
xlabel('Segment'); % Label x-axisient');
title('Average similarity score of each MTL segment')
