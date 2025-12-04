
% Script to process hand-drawn anatomical regions drawn in the volume 
% then convert them to a probability map in fsLR-32k surface space.

%% Step 1: Resample hand-modified ROIs to surface and .7mm volume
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

% Subject BIDS file path regions
hemis = {'L','R'};
surfaces = {'midthickness','white','pial'}; 
segNames = {'LTP','LPRC','LERC','LPHC','RTP','RPRC','RERC','RPHC'};
segColors = {[0 114 189],[217 83 25],[237 177 32], [119 172 48], [0 114 189],... 
    [217 83 25], [237 177 32], [119 172 48]};   % Label colors by ROI type
templateSpace = 'individualMTL_res-2';
templateSpaceNew = 'individual_res-2';
regMatPath = '/mnt/sml_share/HCP/S1200AtlasBIDS32k/from-individualMTL_to-individual_mode-image_xfm.mat';

for s=1:length(subjects)
    subjID = subjects{s};
    anatDir = [studyDir '/fpp/sub-' subjID '/anat']; 
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    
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
        inputPath = [roiDir '/sub-' subjID '_space-' templateSpaceNew '_desc-handDrawn' segNames{r} '_mask.nii.gz'];  
        inputPathMTL = [roiDir '/sub-' subjID '_space-' templateSpace '_desc-handDrawn' segNames{r} '_mask.nii.gz'];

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

%% Step 2: after ROIs have been converted to surface representations, check
%   if there are any discontinuities or abnormally shaped regions, and
%   correct drawings in the volume if needed. Generate border files.

studyDir = '/mnt/sml_share/HCP/derivatives'; 

% Define subject list
subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames), 1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

% Subject BIDS file path regions 
hemis = {'L','R'};
segNames = {'LTP','LPRC','LERC','LPHC','RTP','RPRC','RERC','RPHC'};
segHemis = [1 1 1 1 1 2 2 2 2 2];
spaces = {'individual_den-native','fsLR_den-32k'}; 
dens = {'native','32k'};

for s=1:length(subjects)
    subjID = subjects{s};
    anatDir = [studyDir '/fpp/sub-' subjID '/anat'];
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    
    for sp=1:length(spaces)
     
        % Define anatomical paths
        if ~exist([anatDir 'sub-' subjID '_hemi-L_space-individual_den-32k_midthickness.surf.gii'], 'file')
            for h = 1:2
                surfacePaths{h} = [anatDir '/sub-' subjID '_hemi-' hemis{h} '_space-'...
                    strrep(spaces{sp}, 'fsLR', 'individual') '_midthickness.surf.gii'];
                if strcmpi(dens{sp}, '32k')
                    surfaceROIPaths{h} = [anatDir '/sub-' subjID '_hemi-' hemis{h}...
                        '_space-fsLR_den-32k_desc-cortexAtlas_mask.shape.gii'];
                else
                    surfaceROIPaths{h} = [anatDir '/sub-' subjID '_hemi-' hemis{h}...
                        '_space-' spaces{sp} '_desc-cortexAtlas_mask.shape.gii'];
                end
            end
        end

        for r=1:length(segNames)
            
            % Input ROI path  
            roiPath = [roiDir '/sub-' subjID '_space-' spaces{sp} '_desc-handDrawn' segNames{r} '_dseg.dlabel.nii']; 
            
            % Define intermediate/output paths
            roiScalarPath = fpp.bids.changeName(roiPath,[],[],'mask','.dscalar.nii');
            roiLUTPath = fpp.bids.changeName(roiScalarPath,[],[],'lut','.txt');
            for h=1:2
                roiMetricPaths{h} = fpp.bids.changeName(roiPath,'hemi',hemis{h},'mask','.shape.gii');
            end
            roiBorderPath = fpp.bids.changeName(roiPath,'hemi',hemis{segHemis(r)},[],'.border');
            
            % Split into metric files to apply metric-fill-hole, then recombine
            fpp.wb.command('cifti-label-export-table',roiPath,'1',roiLUTPath); 
            fpp.wb.command('cifti-label-to-roi',roiPath,[],roiScalarPath,'-map 1 -key 1');
            fpp.wb.command('cifti-separate',roiScalarPath,'COLUMN',[],['-metric CORTEX_LEFT '...
                roiMetricPaths{1} ' -metric CORTEX_RIGHT ' roiMetricPaths{2}]);
            fpp.wb.command('metric-fill-holes',surfacePaths{segHemis(r)},...
                roiMetricPaths{segHemis(r)},roiMetricPaths{segHemis(r)});
            fpp.wb.command('metric-remove-islands',surfacePaths{segHemis(r)},...
                roiMetricPaths{segHemis(r)},roiMetricPaths{segHemis(r)});
            fpp.wb.command('cifti-create-dense-scalar',[],[],roiScalarPath,['-left-metric '...
                roiMetricPaths{1} ' -roi-left ' surfaceROIPaths{1} ' -right-metric '...
                roiMetricPaths{2} ' -roi-right ' surfaceROIPaths{2}]);
            fpp.wb.command('cifti-label-import',roiScalarPath,roiLUTPath,roiPath);
            
            % Convert label to border file
            fpp.wb.command('cifti-label-to-border',roiPath,[],[],['-border '...
                surfacePaths{segHemis(r)} ' ' roiBorderPath]);
            
            fpp.util.deleteImageAndJson([{roiScalarPath,roiLUTPath} roiMetricPaths]);
            fpp.util.system(['rm -rf ' roiLUTPath]);
            
            disp(['Finished ' subjID ' ' segNames{r}]);
        end
    end
end

%% Step 3: Convert ROIs from dlabel to dscalar for roiExtract

studyDir = '/mnt/sml_share/HCP/derivatives';

% Define subject list
subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames), 1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects'; 

% Subject BIDS file path regions
segNames = {'LTP','LPRC','LERC','LPHC','RTP','RPRC','RERC','RPHC'}; 
hemis = {'L','R'};
spaces = {'individual_den-native','fsLR_den-32k'};

for s=1:length(subjects)
    subjID = subjects{s};
    anatDir = [studyDir '/fpp/sub-' subjID '/anat'];
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    
    for sp=1:length(spaces)
        
        for r=1:length(segNames)
            roiPath = [roiDir '/sub-' subjID '_space-' spaces{sp} '_desc-handDrawn' segNames{r} '_dseg.dlabel.nii'];
            outputPath = fpp.bids.changeName(roiPath,[],[],'mask','.dscalar.nii');
            fpp.wb.command('cifti-label-to-roi',roiPath,[],outputPath,'-key 1'); 
            disp(['Finished ' subjID ' ' segNames{r}]);
        end
    end
end

%% Step 5: Combine left/right hemisphere dscalar files

studyDir = '/mnt/sml_share/HCP/derivatives';

% Define subject list
subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames), 1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

segNames = {'TP','PRC','ERC','PHC'};
spaces = {'individual_den-native','fsLR_den-32k'};

for s=1:length(subjects)
    subjID = subjects{s};
    roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
    
    for sp=1:length(spaces)
        
        for r=1:length(segNames)
            
            inputPath = [roiDir '/sub-' subjID '_space-' spaces{sp} '_desc-handDrawn' segNames{r} '_mask.dscalar.nii'];
            roiLPath = fpp.bids.changeName(inputPath,'desc',['handDrawnL' segNames{r}]);
            roiRPath = fpp.bids.changeName(inputPath,'desc',['handDrawnR' segNames{r}]);
            
            fpp.wb.command('cifti-math','a+b',[],inputPath,['-var a ' roiLPath ' -var b ' roiRPath]);
            
            disp(['Finished ' subjID ' ' segNames{r}]);
        end
    end
end

%% Step 6: Create and threshold probability map across participants of surface-based hand-drawn ROIs

studyDir = '/mnt/sml_share/HCP/derivatives';
atlasDir = [studyDir '/fpp/group'];

% Define subject list
subjList = dir([studyDir '/phase1/sub-*']);
subjListNames = {subjList.name};
subjects = cell(length(subjListNames), 1);
for f = 1:length(subjListNames)
    subjectID = subjListNames{f}(5:end); 
    subjects{f} = subjectID;
end
subjects = subjects';

hemis = {'L','R'};
segNames = {'LTP','LPRC','LERC','LPHC','RTP','RPRC','RERC','RPHC'}; 

fwhmSm = 3;   % Gradient smoothing kernel FWHM in mm 
sigmaSm = fwhmSm/2.355; % Standard deviation of Gaussian kernel
probThresh = .7;
probThreshStr = 'P7';

for r=1:length(segNames)
    outputPath = [atlasDir '/atlasMTL/space-fsLR_den-32k_desc-handDrawn' segNames{r} '_probseg.dscalar.nii'];
    outputPathSm = [atlasDir '/atlasMTL/space-fsLR_den-32k_desc-handDrawn' segNames{r} 'Sm' int2str(fwhmSm) '_probseg.dscalar.nii'];
    outputPathThr = [atlasDir '/atlasMTL/space-fsLR_den-32k_desc-handDrawn' segNames{r} 'Thr' probThreshStr '_mask.dscalar.nii'];

    % Sum ROIs across subjects to define probability map
    mathString = '(';
    varString = '';
    for s=1:length(subjects)
        subjID = subjects{s};
        roiDir = [studyDir '/phase1/sub-' subjID '/roi'];
        inputPath = [roiDir '/sub-' subjID '_space-fsLR_den-32k_desc-handDrawn' segNames{r} '_mask.dscalar.nii'];

        if s==1
            mathString = [mathString 'r' int2str(s)];
        else
            mathString = [mathString ' + r' int2str(s)];
        end
        varString = [varString ' -var r' int2str(s) ' ' inputPath];
    end
    mathString = [mathString ')/' int2str(length(subjects))];
    fpp.wb.command('cifti-math',mathString,[],outputPath,varString);
    disp(['Wrote ' segNames{r}]);
end

%% OPTIONAL: Smooth probmap and threshold probmap
for s=1:length(subjects)
    for h=1:2
        anatDir = [studyDir '/fpp/sub-hcp100206/anat'];
        surfacePaths{h} = [anatDir '/' fpp.bids.changeName('',{'sub','hemi','space','den'},...
            {'hcp100206',hemis{h},'individual','32k'},'midthickness','.surf.gii')];
    end
    fpp.wb.command('cifti-smoothing',outputPath,[num2str(sigmaSm) ' '...
        num2str(sigmaSm) ' COLUMN'],outputPathSm,['-left-surface '...
        surfacePaths{1} ' -right-surface ' surfacePaths{2}]);

    % Threshold probmap
    mathString = ['r > ' num2str(probThresh)];
    varString = [' -var r ' outputPathSm];
    fpp.wb.command('cifti-math',mathString,[],outputPathThr,varString);
end 
