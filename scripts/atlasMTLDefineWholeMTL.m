%% Script for defining the group-level continuous MTL region for MTL200 atlas analysis

%% For each participant, sum the four regions to define an MTL region
studyDir = '/mnt/sml_share/HCP/derivatives'; 

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects(1:end)';

hemis = {'L','R'};
segNames = {'TP','PRC','ERC','PHC'}; 

% Convert dlabel to dscalar files
for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];  
    for h=1:length(hemis)
        outputPath = [roiDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' hemis{h} 'MTL_mask.dscalar.nii'];
        if ~exist(outputPath,'file') 
            for r=1:length(segNames)  
                roiPath{r} = [roiDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_dseg.dlabel.nii'];
                scalarPath{r} = fpp.bids.changeName(roiPath{r},[],[],'mask','.dscalar.nii');
                fpp.wb.command('cifti-label-to-roi',roiPath{r},[],scalarPath{r},'-key 1'); 
            end

        fpp.wb.command('cifti-math','a+b+c+d',[],outputPath,['-var a ' scalarPath{1} ' -var b ' scalarPath{2} ... 
                ' -var c ' scalarPath{3} ' -var d ' scalarPath{4}]);
        end
    end
    disp(['Combined MTL mask for subject ' subjID]);
end

%% Sum these areas across participants and divide by number of participants to define a probability map 
% for the whole MTL 
studyDir = '/mnt/sml_share/HCP/derivatives'; 
atlasDir = [studyDir '/fpp/group/atlasMTL'];

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

hemis = {'L', 'R'};

fwhmSm = 3;   % Gradient smoothing kernel FWHM in mm 
sigmaSm = fwhmSm/2.355; % Standard deviation of Gaussian kernel

surfacePaths = cell(1, 2);
for h=1:2
    outputPath = [atlasDir '/space-fsLR_den-32k_desc-handDrawn' hemis{h} 'MTL_probseg.dscalar.nii'];
    outputPathSm = [atlasDir '/space-fsLR_den-32k_desc-Sm' int2str(fwhmSm) hemis{h} 'MTL_probseg.dscalar.nii']; 

    % Sum ROIs across subjects to define probability map
    mathString = '(';
    varString = '';
    for s=1:length(subjects)
        subjID = subjects{s};
        roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
        inputPath = [roiDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' hemis{h} 'MTL_mask.dscalar.nii'];

        if s==1
            mathString = [mathString 'r' int2str(s)];
        else
            mathString = [mathString ' + r' int2str(s)];
        end
        varString = [varString ' -var r' int2str(s) ' ' inputPath];
        disp(['Read ' subjID ', ' hemis{h}]);
    end
    mathString = [mathString ')/' int2str(length(subjects))];
    fpp.wb.command('cifti-math',mathString,[],outputPath,varString);

    % Smooth probmap, using hcp103515 midthickness surface
    anatDir = [studyDir '/fpp/sub-hcp103515/anat'];

    % Store the paths for each hemisphere separately
    leftHemiPath = [anatDir '/' fpp.bids.changeName('',{'sub','hemi','space','den'},...
        {'hcp103515', 'L','individual','32k'},'midthickness','.surf.gii')];
    rightHemiPath = [anatDir '/' fpp.bids.changeName('', {'sub','hemi','space','den'}, ...
    {'hcp103515', 'R', 'individual', '32k'}, 'midthickness', '.surf.gii')];

    % For smoothing, pass the correct surface file paths for both hemispheres
    fpp.wb.command('cifti-smoothing',outputPath,[num2str(sigmaSm) ' '...
       num2str(sigmaSm) ' COLUMN'],outputPathSm,['-left-surface '...
       leftHemiPath ' -right-surface ' rightHemiPath]);
end

%% Compute the average size (# of coordinates) in MTL across participants for each hemisphere
studyDir = '/mnt/sml_share/HCP/derivatives'; 
atlasDir = [studyDir '/fpp/group/atlasMTL'];

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

hemis = {'L','R'};
segNames = {'TP','PRC','ERC','PHC'}; 

vertexCounts = zeros(length(subjects),2);
for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    for h=1:2
        inputPath = [roiDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' hemis{h} 'MTL_mask.dscalar.nii'];
        numVertices = fpp.wb.command('-cifti-stats',inputPath,'-reduce SUM');
        numVertices = str2double(numVertices);
        vertexCounts(s,h) = numVertices;
    end
end

%% Choose a threshold for the MTL probability map that matches its size to the average across participants
thresh = 0.05:0.05:1; 
for h=1:2
    probsegPath = [atlasDir '/space-fsLR_den-32k_desc-handDrawn' hemis{h} 'MTL_probseg.dscalar.nii'];
    probMap = fpp.util.readDataMatrix(probsegPath);
    
    for i = 1:length(thresh)
        numVertices(i) = sum(probMap > thresh(i));  
        
        if numVertices(i) <= mean(vertexCounts(:,h))
            probThresh = thresh(i);  
            break  
        else
            continue  
        end
    end

    outputPathThr = [atlasDir '/space-fsLR_den-32k_desc-Thr' hemis{h} 'MTL_mask.dscalar.nii'];

    mathString = ['(x > ' num2str(probThresh) ')'];
    fpp.wb.command('cifti-math',mathString,[],outputPathThr,[' -var x ' probsegPath]);
    disp(['Wrote ' hemis{h} 'MTL mask']);

    % Convert to dlabel file
    MTLColors_LUT = [atlasDir '/MTLColors_LUT.txt'];
    labelOutputPath = fpp.bids.changeName(outputPathThr,[],[],'dseg.dlabel','nii');
    fpp.wb.command('-cifti-label-import', outputPathThr, MTLColors_LUT, labelOutputPath, ' -drop-unused-labels');
    disp(['Wrote ' hemis{h} 'MTL dlabel file']);
end 

%% Compare groupMTL with individual MTL files

studyDir = '/mnt/sml_share/HCP/derivatives'; 
atlasDir = [studyDir '/fpp/group/atlasMTL'];

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

hemis = {'L','R'};
segNames = {'LTP','LPRC','LERC', 'LPHC', ...
    'RTP','RPRC', 'RERC', 'RPHC'}; 

% Initialize the matrix to store Dice coefficients
numSubjects = length(subjects);
diceMatrix = zeros(8, numSubjects);

for s = 1:length(subjects)
    subjID = subjects{s}; 
    subjectsDir = [studyDir '/phase1/sub-' subjID '/roi'];

    for r=1:length(segNames)
        subjectsBWPath = [subjectsDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' segNames{r} '_mask.dscalar.nii'];
        atlasBWPath = [atlasDir '/space-fsLR_den-32k_desc-handDrawn' segNames{r} '_dseg.dlabel.nii'];
    
        % Read the data matrices
    
        subjectsBW = logical(fpp.util.readDataMatrix(subjectsBWPath));
        atlasBW = logical(fpp.util.readDataMatrix(atlasBWPath));
    
        % Compute the Dice coefficient
        similarity = dice(subjectsBW, atlasBW); 
        diceMatrix(r, s) = similarity;
%         % Display score for each subject
%         irrscores = [subjects{s}, hemis{h}, similarity];
%         fprintf('Subject: %s, Hemisphere: %s, Average Dice Coefficient: %f\n', subjects{s}, hemis{h}, similarity)     
    end 
end

% Compute the average Dice coefficient for each segment
averageDice = mean(diceMatrix, 2);

% Display overall similarity scores
for r = 1:length(segNames)
    fprintf('Region: %s, Average Dice Coefficient: %f\n', segNames{r}, averageDice(r));
end

%% Same, but in the volume
%% 

studyDir = '/mnt/sml_share/HCP/derivatives'; 

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects(1:end)';

hemis = {'L','R'};
segNames = {'TP','PRC','ERC','PHC'}; 

% Convert dlabel to dscalar files
for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];  
    for h=1:length(hemis)
        for r=1:length(segNames)  
            roiPath = [roiDir '/sub-' subjID '_space-MNI152NLin6Asym_res-2_desc-handDrawn'];
            outputPath = [roiDir '/sub-' subjID '_space-MNI152NLin6Asym_res-2_desc-handDrawn' hemis{h} 'MTL_mask.nii.gz'];
            
            TPPath = [roiPath hemis{h} 'TP_mask.nii.gz'];
            PRCPath = [roiPath hemis{h} 'PRC_mask.nii.gz'];
            ERCPath = [roiPath hemis{h} 'ERC_mask.nii.gz'];
            PHCPath = [roiPath hemis{h} 'PHC_mask.nii.gz'];
    
            fpp.fsl.maths(TPPath,['-add ' PRCPath ' -add ' ERCPath ' -add ' PHCPath],outputPath);
        end
    end
    disp(['Combined MTL mask for subject ' subjID]);
end

%% Define probability map

studyDir = '/mnt/sml_share/HCP/derivatives'; 
atlasDir = [studyDir '/fpp/group/atlasMTL'];

% Define subject list
subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

hemis = {'L','R'};

for h=1:2
    cmd = '';
    for s=2:length(subjects)
        subjID = subjects{s};
        roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
        inputPath = [roiDir '/sub-' subjID '_space-MNI152NLin6Asym_res-2_desc-handDrawn' hemis{h} 'MTL_mask.nii.gz'];
        cmd = [cmd ' -add ' inputPath];
    end
    cmd = [cmd ' -div ' int2str(length(subjects))];

    subjID = subjects{1};
    inputPath = [studyDir '/phase1/sub-' subjID '/roi/sub-' subjID '_space-MNI152NLin6Asym_res-2_desc-handDrawn' ....
        hemis{h} 'MTL_mask.nii.gz'];
    outputPath = [atlasDir '/space-MNI152NLin6Asym_res-2_desc-' hemis{h} 'MTLCrossSub_probseg.nii.gz'];
    fpp.fsl.maths(inputPath,cmd,outputPath);
    disp(['Wrote ' hemis{h} 'MTL']);
end

%% Compute the average size (# of coordinates) in MTL across participants for each hemisphere

studyDir = '/mnt/sml_share/HCP/derivatives'; 
atlasDir = [studyDir '/fpp/group/atlasMTL'];

subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames),1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

hemis = {'L','R'};

voxelCounts = zeros(length(subjects),2);
for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    for h=1:2
        inputPath = [roiDir '/sub-' subjID '_space-MNI152NLin6Asym_res-2_desc-handDrawn' hemis{h} 'MTL_mask.nii.gz'];
        [~, result] = fpp.util.system(['fslstats ' inputPath ' -V']);
        result = strsplit(result);
        numVoxels = str2double(result{1});
        voxelCounts(s, h) = numVoxels;
    end
    disp(['Read ' subjID]);
end

% Choose a threshold for the MTL probability map that matches its size to the average across participants

thresh = 0.05:0.05:1; 
for h=1:2
    outputPath = [atlasDir '/space-MNI152NLin6Asym_res-2_desc-' hemis{h} 'MTLCrossSub_probseg.nii.gz'];
    probMat = fpp.util.readDataMatrix(outputPath);
    
    for i = 1:length(thresh)
        numVertices(i) = sum(probMat > thresh(i));  
        
        if numVertices(i) <= mean(voxelCounts(:,h))
            probThresh = thresh(i);
            break  
        else
            continue  
        end
    end

    outputPathThr = [atlasDir '/space-MNI152NLin6Asym_res-2_desc-Thr' hemis{h} 'MTL_probseg.nii.gz'];

    fpp.fsl.maths(outputPath, [' -thr ' num2str(probThresh) ' -bin '], outputPathThr);
    disp(['Wrote ' hemis{h} 'MTL']);
end

