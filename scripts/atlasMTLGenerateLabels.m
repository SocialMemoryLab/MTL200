%% Script to convert probabilistic atlas to binary surface labels

studyDir = '/mnt/sml_share/HCP/derivatives';
atlasDir = [studyDir '/fpp/group/atlasMTL'];

hemis = {'L','R'};
segNames = {'TP','PRC','ERC','PHC'};

% Load Thr MTL files into one matrix
scalarOutputPaths = cell(2, length(segNames));

for h=1:2
    ThrMTLPath = [atlasDir '/space-fsLR_den-32k_desc-Thr' hemis{h} 'MTL_dseg.dlabel.nii'];
    [ThrMTLMat, hdr] = fpp.util.readDataMatrix(ThrMTLPath);

    % Add columns for each subregions and load probseg files into those columns
    for r=1:length(segNames)
        probsegPath = [atlasDir '/space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_probseg.dscalar.nii'];
        ThrMTLMat(:,r+1) = fpp.util.readDataMatrix(probsegPath);
    end 
    % Remove all rows where the first column has a 0 value
    zeroIdx = find(~ThrMTLMat(:,1));

    % Simultaneously iterate through each row of the columns within a single
    % hemisphere a find the one with the greatest value. Replace this value
    % with 1 and change the others to 0
    for row = 1:size(ThrMTLMat, 1)
        if ~ismember(row, zeroIdx)
            [~, maxIdx] = max(ThrMTLMat(row, 2:5), [], 2);
            ThrMTLMat(row, 2:5) = 0;
            ThrMTLMat(row, maxIdx + 1) = 1;
        else
            ThrMTLMat(row, 2:5) = 0;
        end 
    end 

    % Extract the columns corresponding to each subregion and write a new
    % dlabel file 
    for r=1:length(segNames)
        roiVec = ThrMTLMat(:,r+1);
        newVal = ['handDrawn' hemis{h} segNames{r}];
        labelOutputPath = fpp.bids.changeName(probsegPath,'desc',newVal,'dseg.dlabel','.nii');
        fpp.util.writeDataMatrix(roiVec, hdr, labelOutputPath);

        % Convert to dscalar
        scalarOutputPaths{h,r} = [atlasDir '/space-fsLR_den-32k_desc-handDrawn' hemis{h} segNames{r} '_mask.dscalar.nii'];
        fpp.wb.command('-cifti-label-to-roi', labelOutputPath, scalarOutputPaths{h,r}, ' -key 1'); 

        % Assign new values to each region 
        key = (h - 1) * length(segNames) + r;
        mathString = ['(x > 0) * ' num2str(key)];
        fpp.wb.command('-cifti-math', mathString, [], scalarOutputPaths{h,r}, [' -var x ' scalarOutputPaths{h,r}]);
        disp(['Wrote ' hemis{h} segNames{r} ' dscalar file']);
    end
end 

% Remove islands
hemis = {'L', 'R'};
cortexSides = {'CORTEX_LEFT', 'CORTEX_RIGHT'};
metricSides = {'left', 'right'};

for r=1:length(segNames)
    for h=1:2
        hemi = hemis{h};
        oppHemi = hemis{3-h};
    
        % Define metric path
        metricPaths{h} = fullfile(atlasDir, ...
            ['hemi-' hemi '_space-fsLR_den-32k_desc-handDrawn' segNames{r} '_dseg.label.gii']);
    
        % Define output path for unlabeled opposite hemisphere
        unlabeledPaths{h} = fpp.bids.changeName(scalarOutputPaths{h,r}, ...
            {'hemi','desc'}, {oppHemi,'unlabeled'}, 'dseg.label', '.gii');

        roiCortex{h} = fullfile(studyDir, ['/fpp/sub-hcp100206/anat/sub-hcp100206_hemi-' hemi ...
            '_space-fsLR_den-32k_desc-cortexAtlas_mask.shape.gii']);
    
        % Define command argument for wb_command
        metricArg{h} = ['-metric ' cortexSides{h} ' ' metricPaths{h} ' -roi ' roiCortex{h}]; 
        unlabeledArg{h} = ['-metric ' cortexSides{3-h} ' ' unlabeledPaths{h} ' -roi ' roiCortex{3-h}];  
    end  

    % Separate labeled hemisphere and corresponding unlabeled hemisphere
    % for each region
    for h=1:2
        fpp.wb.command('cifti-separate',scalarOutputPaths{h,r},'COLUMN',[],metricArg{h});  
        fpp.wb.command('cifti-separate',scalarOutputPaths{h,r},'COLUMN',[],unlabeledArg{h}); 
    end 

    % Remove islands from GIFTI files
    for h=1:2
        surfacePaths{h} = [studyDir '/fpp/sub-hcp100206/anat/sub-hcp100206_hemi-' hemis{h} ...
            '_space-individual_den-32k_midthickness.surf.gii'];
        fpp.wb.command('-metric-remove-islands',surfacePaths{h},metricPaths{h},metricPaths{h});
    end

    % Define paths and arguments for creating dense scalar
    metricArg = cell(1,2);
    unlabeledArg = cell(1,2);
    roiArg = cell(1,2);
    for h=1:2
        metricArg{h} = fullfile(['-' metricSides{h} '-metric ' metricPaths{h}]);
        unlabeledArg{h} = fullfile(['-' metricSides{3-h} '-metric ' unlabeledPaths{h}]);
        roiArg{h} = fullfile([' -roi-' metricSides{h} ' ' roiCortex{h}]);
    end

    % Convert to dscalar
    for h=1:2
        if h==1
            args = [metricArg{h}, roiArg{h}, ' ', unlabeledArg{h}, roiArg{3-h}];
        else
            args = [unlabeledArg{h}, roiArg{3-h}, ' ', metricArg{h}, roiArg{h}];
        end 
        fpp.wb.command('cifti-create-dense-scalar',[],[],scalarOutputPaths{h,r},args);

        % Assign key values to each region
        key = (h-1) * length(segNames) + r;
        mathString = ['(x > 0) * ' num2str(key)];
        fpp.wb.command('-cifti-math', mathString, [], scalarOutputPaths{h,r}, [' -var x ' scalarOutputPaths{h,r}]);
        
        disp(['Wrote ' hemis{h} segNames{r} ' dscalar file (islands removed)']);
    end
end 

% Combine into a two-hemisphere atlas
MTL200ScalarPath = [atlasDir '/space-fsLR_den-32k_desc-MTL200_mask.dscalar.nii'];

fpp.wb.command('cifti-math','a+b+c+d+e+f+g+h',MTL200ScalarPath, ... 
    [' -var a ' scalarOutputPaths{1,1} ' -var b ' scalarOutputPaths{1,2} ... 
    ' -var c ' scalarOutputPaths{1,3} ' -var d ' scalarOutputPaths{1,4} ...
    ' -var e ' scalarOutputPaths{2,1} ' -var f ' scalarOutputPaths{2,2} ...
    ' -var g ' scalarOutputPaths{2,3} ' -var h ' scalarOutputPaths{2,4}]);     

% Convert back to dlabel
MTL200Colors_LUT = [atlasDir '/MTL200Colors_LUT.txt'];
MTL200LabelPath = fpp.bids.changeName(MTL200ScalarPath,[],[],'dseg.dlabel','nii');
fpp.wb.command('-cifti-label-import',MTL200ScalarPath,MTL200Colors_LUT,MTL200LabelPath);   
disp('Wrote MTL200 dlabel file');

%% Volumetric atlas

studyDir = '/mnt/sml_share/HCP/derivatives';
atlasDir = [studyDir '/fpp/group/atlasMTL'];

hemis = {'L','R'};
segNames = {'TP','PRC','ERC','PHC'};
segColors = {[0 114 188], [216 82 24], [237 177 31], [119 172 47]};

% Load Thr MTL files into one matrix
for h=1:2
    ThrMTLPath = [atlasDir '/space-MNI152NLin6Asym_res-2_desc-Thr' hemis{h} 'MTL_probseg.nii.gz'];
    [ThrMTLMat, hdr] = fpp.util.readDataMatrix(ThrMTLPath);

    % Add columns for each subregions and load probseg files into those columns
    probsegMat = ThrMTLMat;
    for r=1:length(segNames)
        probsegPath = [atlasDir '/space-MNI152NLin6Asym_res-2_desc-handDrawn' hemis{h} segNames{r} '_probseg.nii.gz'];
        probsegMat(:,r+1) = fpp.util.readDataMatrix(probsegPath);
    end 

    % Mask out zero rows
    isNonZero = probsegMat(:,1) ~= 0;
    
    % Find the max in columns 2:5 for each row
    [~, maxIdx] = max(probsegMat(:,2:5), [], 2);
    
    % Zero out cols 2:5 for all
    probsegMat(:,2:5) = 0;
    
    % Assign 1 to the max column for nonzero rows only
    idx = find(isNonZero);
    linearIdx = sub2ind(size(probsegMat), idx, maxIdx(isNonZero) + 1); % +1 to account for offset
    probsegMat(linearIdx) = 1;

    % Extract the columns corresponding to each subregion and write a new
    % dlabel file 
    for r=1:length(segNames)
        roiVec = probsegMat(:,r+1);
        newVal = ['handDrawnThr' hemis{h} segNames{r}];
        outputPath = fpp.bids.changeName(probsegPath,'desc',newVal,'mask',[]);
        fpp.util.writeDataMatrix(roiVec, hdr, outputPath);

        disp(['Wrote ' hemis{h} segNames{r}]);
    end
end 