% Script for creating the MTL200 volume-based atlas. Defines volumetric files in individual space, 
% then converts to MNI space with FNIRT, then combines across participants.

%% Step 1: Define files in individual space

studyDir = '/mnt/sml_share/HCP/derivatives'; 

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
segNames = {'TP','PRC','ERC','PHC'}; 

for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    anatDir = [studyDir '/fpp/sub-' subjID '/anat'];
    %xfmLinPath = [anatDir '/sub-' subjID '_from-individual_to-MNI152NLin6Asym_mode-image_xfm.mat'];
    xfmPath = [anatDir '/sub-' subjID '_from-individual_to-MNI152NLin6Asym_mode-image_xfm.nii.gz'];
    refPath = [roiDir '/sub-' subjID '_space-individual_res-2_desc-handDrawnLERC_mask.nii.gz'];
    for r=1:length(segNames)
        for h=1:2
            roiPath = [roiDir '/sub-' subjID '_space-individual_res-2_desc-handDrawn' hemis{h} segNames{r} '_mask.nii.gz'];
            outputPath = fpp.bids.changeName(roiPath,{'space'},{'MNI152NLin6Asym'});
            if exist(outputPath,'file'), continue; end
            fpp.fsl.moveImage(roiPath,refPath,outputPath,[],'warp',xfmPath,'interp','nn');
            disp(['Wrote ' subjID ' ' hemis{h} segNames{r}]);
        end
    end
end

%% Step 2: Combine MTL subregions across participants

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
segNames = {'TP','PRC','ERC','PHC'}; 

% Loop through ROIs
for r=1:length(segNames)
    for h=1:2
        cmd = '';
        for s=2:length(subjects)
            subjID = subjects{s};
            roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
            inputPath = [roiDir '/sub-' subjID '_space-MNI152NLin6Asym_res-2_desc-handDrawn' hemis{h} segNames{r} '_mask.nii.gz'];
            cmd = [cmd ' -add ' inputPath];
        end
        cmd = [cmd ' -div ' int2str(length(subjects))];
        subjID = subjects{1};
        inputPath = [studyDir '/phase1/sub-' subjID '/roi/sub-' subjID '_space-MNI152NLin6Asym_res-2_desc-handDrawn' ....
            hemis{h} segNames{r} '_mask.nii.gz'];
        outputPath = [atlasDir '/space-MNI152NLin6Asym_res-2_desc-handDrawn' hemis{h} segNames{r} 'CrossSub_probseg.nii.gz'];
        fpp.fsl.maths(inputPath,cmd,outputPath);
        disp(['Wrote ' hemis{h} segNames{r}]);
    end
end

%% OPTIONAL: Smooth and threshold probabilistic atlas

% Binarize probseg map into mask
maskThresh = .25;
fwhm = 5;

% Loop through ROIs
for r=1:length(segNames)
    for h=1:2
        cmd = ['-thr ' num2str(maskThresh) ' -bin'];
        inputPath = [atlasDir '/space-MNI152NLin6Asym_res-2_desc-handDrawn' hemis{h} segNames{r} 'CrossSub_probseg.nii.gz'];
        tmpPath = fpp.bids.changeName(inputPath,'desc',['handDrawn' hemis{h} segNames{r} 'tmpMask']);
        smoothPath = fpp.bids.changeName(inputPath,'desc',['handDrawn' hemis{h} segNames{r} 'CrossSubSm' (num2str(fwhm))]);
        outputPath = fpp.bids.changeName(inputPath,'desc',['handDrawn' hemis{h} segNames{r} 'SearchSpace'],'mask');
        
        fpp.fsl.maths(inputPath,'-bin',tmpPath);    % Generate mask to smooth within
        fpp.util.smoothInMask(inputPath,tmpPath,fwhm,smoothPath);    % Smooth probseg
        fpp.fsl.maths(smoothPath,cmd,outputPath);    % Threshold probseg to mask
        fpp.wb.command('volume-fill-holes',outputPath,[],outputPath);
        fpp.util.deleteImageAndJson(tmpPath);
    end
end
