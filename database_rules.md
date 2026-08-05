rules_version = '2';

service cloud.firestore {
  match /databases/{database}/documents {

    /* ========== Helpers ========== */

    function signedIn() {
      return request.auth != null;
    }

    function hasAuthEmail() {
      return signedIn() && request.auth.token.email != null;
    }

    function hasExisting(field) {
      return field in resource.data;
    }

    function hasIncoming(field) {
      return field in request.resource.data;
    }

    function requires(keys) {
      return request.resource.data.keys().hasAll(keys);
    }

    function onlyIncoming(keys) {
      return request.resource.data.keys().hasOnly(keys);
    }

    function onlyChanged(keys) {
      return request.resource.data.diff(resource.data).affectedKeys().hasOnly(keys);
    }

    function voiceOwner(uid) {
      return signedIn() && request.auth.uid == uid;
    }

    function optionalVoiceNumber(data, key, minimum, maximum) {
      return !(key in data)
             || (data[key] is number && data[key] >= minimum && data[key] <= maximum);
    }

    function validVoiceMetrics(metrics) {
      return metrics is map
             && metrics.keys().hasOnly([
               'averagePitchHz', 'medianPitchHz', 'minimumPitchHz', 'maximumPitchHz',
               'comfortableLowHz', 'comfortableHighHz', 'pitchRangeHz',
               'pitchRangeSemitones', 'pitchVariation', 'voicedPercentage',
               'speakingRateWordsPerMinute', 'averagePauseDuration',
               'vocalStabilityScore', 'estimatedResonanceScore', 'confidenceScore'
             ])
             && metrics.confidenceScore is number
             && metrics.confidenceScore >= 0 && metrics.confidenceScore <= 1
             && optionalVoiceNumber(metrics, 'averagePitchHz', 30, 1500)
             && optionalVoiceNumber(metrics, 'medianPitchHz', 30, 1500)
             && optionalVoiceNumber(metrics, 'minimumPitchHz', 30, 1500)
             && optionalVoiceNumber(metrics, 'maximumPitchHz', 30, 1500)
             && optionalVoiceNumber(metrics, 'comfortableLowHz', 30, 1500)
             && optionalVoiceNumber(metrics, 'comfortableHighHz', 30, 1500)
             && optionalVoiceNumber(metrics, 'pitchRangeHz', 0, 1470)
             && optionalVoiceNumber(metrics, 'pitchRangeSemitones', 0, 72)
             && optionalVoiceNumber(metrics, 'pitchVariation', 0, 36)
             && optionalVoiceNumber(metrics, 'voicedPercentage', 0, 100)
             && optionalVoiceNumber(metrics, 'speakingRateWordsPerMinute', 0, 500)
             && optionalVoiceNumber(metrics, 'averagePauseDuration', 0, 60)
             && optionalVoiceNumber(metrics, 'vocalStabilityScore', 0, 100)
             && optionalVoiceNumber(metrics, 'estimatedResonanceScore', 0, 100);
    }

    function validVoiceAudioPath(uid, sessionId, data) {
      return !('audioStoragePath' in data)
             || data.audioStoragePath == 'voice_recordings/' + uid + '/' + sessionId + '/analysis.caf'
             || data.audioStoragePath == 'voice_recordings/' + uid + '/' + sessionId + '/analysis.wav'
             || data.audioStoragePath == 'voice_recordings/' + uid + '/' + sessionId + '/analysis.m4a'
             || data.audioStoragePath == 'voice_recordings/' + uid + '/' + sessionId + '/analysis.aac';
    }

    function validVoiceSessionContext(data) {
      return !('context' in data)
             || (data.context is map
                 && data.context.keys().hasOnly(['trainingMinutes', 'completedExerciseId', 'comfortScore',
                   'reportedStrain', 'reportedHoarseness', 'reportedPain', 'microphoneRoute',
                   'recordingEnvironment', 'signalQualityScore'])
                 && data.context.trainingMinutes is number
                 && data.context.trainingMinutes >= 0 && data.context.trainingMinutes <= 120
                 && data.context.reportedStrain is bool
                 && data.context.reportedHoarseness is bool
                 && data.context.reportedPain is bool
                 && optionalVoiceNumber(data.context, 'comfortScore', 1, 5)
                 && optionalVoiceNumber(data.context, 'signalQualityScore', 0, 1)
                 && (!('recordingEnvironment' in data.context)
                     || data.context.recordingEnvironment in ['quiet', 'some_background_noise', 'noisy']));
    }

    function validVoiceSessionCheckin(data) {
      return !('checkin' in data)
             || (data.checkin is map
                 && data.checkin.keys().hasOnly(['comfortScore', 'strainScore', 'hoarseness', 'pain'])
                 && optionalVoiceNumber(data.checkin, 'comfortScore', 1, 5)
                 && optionalVoiceNumber(data.checkin, 'strainScore', 0, 5)
                 && data.checkin.hoarseness is bool && data.checkin.pain is bool);
    }

    function validVoiceAggregate(value) {
      return value is map
             && value.keys().hasOnly(['sessionCount', 'averagePitchHz', 'medianPitchHz',
               'comfortableLowHz', 'comfortableHighHz', 'averageStabilityScore', 'averageComfortScore'])
             && value.sessionCount is int && value.sessionCount >= 0
             && optionalVoiceNumber(value, 'averagePitchHz', 30, 1500)
             && optionalVoiceNumber(value, 'medianPitchHz', 30, 1500)
             && optionalVoiceNumber(value, 'comfortableLowHz', 30, 1500)
             && optionalVoiceNumber(value, 'comfortableHighHz', 30, 1500)
             && optionalVoiceNumber(value, 'averageStabilityScore', 0, 100)
             && optionalVoiceNumber(value, 'averageComfortScore', 1, 5);
    }

    function validVoiceSnapshot(value) {
      return value is map
             && value.keys().hasOnly(['sessionId', 'createdAt', 'recordingType', 'averagePitchHz',
               'medianPitchHz', 'comfortableLowHz', 'comfortableHighHz', 'stabilityScore', 'confidenceScore'])
             && value.sessionId is string && value.createdAt is timestamp
             && value.recordingType in ['baseline', 'standardPhrase', 'freeSpeech', 'sustainedVowel', 'pitchGlide', 'exercise']
             && optionalVoiceNumber(value, 'averagePitchHz', 30, 1500)
             && optionalVoiceNumber(value, 'medianPitchHz', 30, 1500)
             && optionalVoiceNumber(value, 'comfortableLowHz', 30, 1500)
             && optionalVoiceNumber(value, 'comfortableHighHz', 30, 1500)
             && optionalVoiceNumber(value, 'stabilityScore', 0, 100)
             && value.confidenceScore is number && value.confidenceScore >= 0 && value.confidenceScore <= 1;
    }

    function validVoicePlanDay(value) {
      return value is map
             && value.keys().hasOnly(['day', 'exerciseIds', 'isRestDay'])
             && value.day is int && value.day >= 1 && value.day <= 7
             && value.exerciseIds is list && value.exerciseIds.size() <= 6
             && value.isRestDay is bool;
    }

    function validVoiceWeeklyPlan(value) {
      return value is map
             && value.keys().hasOnly(['week', 'dailyTargetMinutes', 'sessions', 'safetyHold', 'generatedAt'])
             && value.week is int && value.week >= 1 && value.week <= 52
             && value.dailyTargetMinutes is int && value.dailyTargetMinutes >= 0 && value.dailyTargetMinutes <= 30
             && value.safetyHold is bool && value.generatedAt is timestamp
             && value.sessions is list && value.sessions.size() == 7
             && validVoicePlanDay(value.sessions[0]) && validVoicePlanDay(value.sessions[1])
             && validVoicePlanDay(value.sessions[2]) && validVoicePlanDay(value.sessions[3])
             && validVoicePlanDay(value.sessions[4]) && validVoicePlanDay(value.sessions[5])
             && validVoicePlanDay(value.sessions[6]);
    }

    function validVoiceSafetyCheckin(value) {
      return value is map
             && value.keys().hasOnly(['hasThroatPain', 'isUnusuallyHoarse',
               'speakingFeelsEffortful', 'trainedHeavilyYesterday'])
             && value.hasThroatPain is bool && value.isUnusuallyHoarse is bool
             && value.speakingFeelsEffortful is bool && value.trainedHeavilyYesterday is bool;
    }

    function validVoiceSessionReflection(value) {
      return value is map
             && value.keys().hasOnly(['comfortScore', 'feltThroatTension', 'experiencedPain',
               'becameHoarse', 'difficultyScore', 'wouldRepeat'])
             && value.comfortScore is int && value.comfortScore >= 1 && value.comfortScore <= 5
             && value.feltThroatTension is bool && value.experiencedPain is bool
             && value.becameHoarse is bool
             && value.difficultyScore is int && value.difficultyScore >= 1 && value.difficultyScore <= 5
             && value.wouldRepeat is bool;
    }

    function validVoiceReminderSchedule(value) {
      return value is map
             && value.keys().hasOnly(['weekdays', 'hour', 'minute'])
             && value.weekdays is list && value.weekdays.size() >= 1 && value.weekdays.size() <= 7
             && value.hour is int && value.hour >= 0 && value.hour <= 23
             && value.minute is int && value.minute >= 0 && value.minute <= 59;
    }

    function validVoiceProfile(uid) {
      return request.resource.data.keys().hasOnly([
               'userId', 'updatedAt', 'schemaVersion', 'firstBaselineSessionId',
               'latestSessionId', 'firstBaseline', 'latestSession', 'sevenDayAggregate', 'thirtyDayAggregate',
               'allTimeAggregate', 'currentStreak', 'longestStreak',
               'preferredGoals', 'safetySettings', 'lastTrainingDate', 'goals',
               'experienceLevel', 'preferredDailyMinutes', 'recordingPrivacyMode',
               'remindersEnabled', 'baselineCompleted', 'hasCurrentThroatPain',
               'hasPersistentHoarseness', 'previouslyWorkedWithVoiceCoach',
               'reminderSchedule', 'onboardingCompletedAt', 'weeklyPlan'
             ])
             && request.resource.data.userId == uid
             && request.resource.data.updatedAt is timestamp
             && request.resource.data.schemaVersion == 1
             && validVoiceAggregate(request.resource.data.sevenDayAggregate)
             && validVoiceAggregate(request.resource.data.thirtyDayAggregate)
             && validVoiceAggregate(request.resource.data.allTimeAggregate)
             && (!('firstBaseline' in request.resource.data) || validVoiceSnapshot(request.resource.data.firstBaseline))
             && (!('latestSession' in request.resource.data) || validVoiceSnapshot(request.resource.data.latestSession))
             && request.resource.data.currentStreak is int && request.resource.data.currentStreak >= 0
             && request.resource.data.longestStreak is int
             && request.resource.data.longestStreak >= request.resource.data.currentStreak
             && request.resource.data.preferredGoals is list && request.resource.data.preferredGoals.size() <= 20
             && request.resource.data.safetySettings is map
             && request.resource.data.safetySettings.stopOnPain is bool
             && request.resource.data.safetySettings.stopOnHoarseness is bool
             && (!('lastTrainingDate' in request.resource.data) || request.resource.data.lastTrainingDate is timestamp)
             && (!('goals' in request.resource.data) || (request.resource.data.goals is list && request.resource.data.goals.size() >= 1 && request.resource.data.goals.size() <= 10))
             && (!('experienceLevel' in request.resource.data) || request.resource.data.experienceLevel in ['new', 'some_experience', 'experienced'])
             && (!('preferredDailyMinutes' in request.resource.data) || (request.resource.data.preferredDailyMinutes is int && request.resource.data.preferredDailyMinutes >= 5 && request.resource.data.preferredDailyMinutes <= 20))
             && (!('recordingPrivacyMode' in request.resource.data) || request.resource.data.recordingPrivacyMode in ['do_not_upload', 'temporary_analysis', 'save_recordings', 'metrics_only'])
             && (!('remindersEnabled' in request.resource.data) || request.resource.data.remindersEnabled is bool)
             && (!('baselineCompleted' in request.resource.data) || request.resource.data.baselineCompleted is bool)
             && (!('hasCurrentThroatPain' in request.resource.data) || request.resource.data.hasCurrentThroatPain is bool)
             && (!('hasPersistentHoarseness' in request.resource.data) || request.resource.data.hasPersistentHoarseness is bool)
             && (!('previouslyWorkedWithVoiceCoach' in request.resource.data) || request.resource.data.previouslyWorkedWithVoiceCoach is bool)
             && (!('reminderSchedule' in request.resource.data) || validVoiceReminderSchedule(request.resource.data.reminderSchedule))
             && (!('onboardingCompletedAt' in request.resource.data) || request.resource.data.onboardingCompletedAt is timestamp)
             && (!('weeklyPlan' in request.resource.data) || validVoiceWeeklyPlan(request.resource.data.weeklyPlan));
    }

    function isValidBloodMarker(marker) {
      return marker is map
             && marker.markerId is string
             && marker.name is string
             && marker.category is string
             && marker.value is number
             && marker.unit is string
             && (!('referenceMin' in marker) || marker.referenceMin == null || marker.referenceMin is number)
             && (!('referenceMax' in marker) || marker.referenceMax == null || marker.referenceMax is number)
             && (!('optimalMin' in marker) || marker.optimalMin == null || marker.optimalMin is number)
             && (!('optimalMax' in marker) || marker.optimalMax == null || marker.optimalMax is number)
             && marker.flag in ['low', 'normal', 'high', 'unknown']
             && marker.trend in ['up', 'down', 'stable', 'new'];
    }

    function isValidBloodMarkers(markers) {
      return markers is list
             && markers.size() <= 250
             && (markers.size() == 0 || isValidBloodMarker(markers[0]))
             && (markers.size() <= 1 || isValidBloodMarker(markers[1]))
             && (markers.size() <= 2 || isValidBloodMarker(markers[2]))
             && (markers.size() <= 3 || isValidBloodMarker(markers[3]))
             && (markers.size() <= 4 || isValidBloodMarker(markers[4]))
             && (markers.size() <= 5 || isValidBloodMarker(markers[5]))
             && (markers.size() <= 6 || isValidBloodMarker(markers[6]))
             && (markers.size() <= 7 || isValidBloodMarker(markers[7]))
             && (markers.size() <= 8 || isValidBloodMarker(markers[8]))
             && (markers.size() <= 9 || isValidBloodMarker(markers[9]));
    }

    function isValidBloodTestFor(uid) {
      return requires([
               'id',
               'userId',
               'testName',
               'labName',
               'testDate',
               'createdAt',
               'updatedAt',
               'fastingStatus',
               'notes',
               'source',
               'status',
               'markers'
             ])
             && request.resource.data.userId == uid
             && request.resource.data.testDate is timestamp
             && request.resource.data.markers is list
             && request.resource.data.fastingStatus in ['fasted', 'not_fasted', 'unknown']
             && request.resource.data.source in ['manual', 'pdf_upload', 'image_upload']
             && request.resource.data.status in ['normal', 'attention', 'critical_unknown']
             && isValidBloodMarkers(request.resource.data.markers);
    }

    function isValidLevelModelPoint(point) {
      return point is map
             && point.time is timestamp
             && point.estimatedActiveAmount is number
             && point.relativeLevelPercent is number
             && point.relativeLevelPercent >= 0
             && point.relativeLevelPercent <= 100;
    }

    function isValidLevelModelPoints(points) {
      return points is list
             && points.size() <= 1000
             && (points.size() == 0 || isValidLevelModelPoint(points[0]))
             && (points.size() <= 1 || isValidLevelModelPoint(points[1]))
             && (points.size() <= 2 || isValidLevelModelPoint(points[2]))
             && (points.size() <= 3 || isValidLevelModelPoint(points[3]))
             && (points.size() <= 4 || isValidLevelModelPoint(points[4]))
             && (points.size() <= 5 || isValidLevelModelPoint(points[5]))
             && (points.size() <= 6 || isValidLevelModelPoint(points[6]))
             && (points.size() <= 7 || isValidLevelModelPoint(points[7]))
             && (points.size() <= 8 || isValidLevelModelPoint(points[8]))
             && (points.size() <= 9 || isValidLevelModelPoint(points[9]));
    }

    function isValidLevelModelFor(uid) {
      return requires([
               'id',
               'userId',
               'compoundName',
               'protocolId',
               'generatedAt',
               'halfLifeHours',
               'doseUnit',
               'points'
             ])
             && request.resource.data.userId == uid
             && request.resource.data.compoundName is string
             && request.resource.data.protocolId is string
             && request.resource.data.generatedAt is timestamp
             && request.resource.data.halfLifeHours is number
             && request.resource.data.halfLifeHours > 0
             && request.resource.data.doseUnit is string
             && isValidLevelModelPoints(request.resource.data.points);
    }

    /* ========== Identity ========== */

    function hasUsableExistingOwnerUid() {
      return hasExisting('ownerUid')
             && resource.data.ownerUid is string
             && resource.data.ownerUid != '';
    }

    function isOwnerExisting() {
      return signedIn()
             && hasUsableExistingOwnerUid()
             && resource.data.ownerUid == request.auth.uid;
    }

    function isOwnerIncoming() {
      return signedIn()
             && hasIncoming('ownerUid')
             && request.resource.data.ownerUid == request.auth.uid;
    }

    function ownerImmutable() {
      return hasExisting('ownerUid') == hasIncoming('ownerUid')
             && (
               !hasExisting('ownerUid')
               || request.resource.data.ownerUid == resource.data.ownerUid
             );
    }

    function ownerImmutableOrLegacyBackfill() {
      return ownerImmutable()
             || (
               signedIn()
               && !hasUsableExistingOwnerUid()
               && hasIncoming('ownerUid')
               && request.resource.data.ownerUid == request.auth.uid
             );
    }

    function emailMatchesExisting() {
      return hasAuthEmail()
             && hasExisting('email')
             && resource.data.email == request.auth.token.email;
    }

    function emailMatchesIncoming() {
      return hasAuthEmail()
             && hasIncoming('email')
             && request.resource.data.email == request.auth.token.email;
    }

    function emailImmutable() {
      return hasExisting('email') == hasIncoming('email')
             && (
               !hasExisting('email')
               || request.resource.data.email == resource.data.email
             );
    }

    function participantsImmutable() {
      return hasExisting('participantUids') == hasIncoming('participantUids')
             && (
               !hasExisting('participantUids')
               || request.resource.data.participantUids == resource.data.participantUids
             );
    }

    /* ========== Subscription Safety ========== */

    function planImmutable() {
      return hasExisting('plan') == hasIncoming('plan')
             && (
               !hasExisting('plan')
               || request.resource.data.plan == resource.data.plan
             )
             && hasExisting('subscription') == hasIncoming('subscription')
             && (
               !hasExisting('subscription')
               || request.resource.data.subscription == resource.data.subscription
             )
             && hasExisting('tier') == hasIncoming('tier')
             && (
               !hasExisting('tier')
               || request.resource.data.tier == resource.data.tier
             );
    }

    function referralsCountImmutable() {
      return hasExisting('referralsCount') == hasIncoming('referralsCount')
             && (
               !hasExisting('referralsCount')
               || request.resource.data.referralsCount == resource.data.referralsCount
             );
    }

    function isLegacyEmailOwnerExisting() {
      return signedIn()
             && !hasUsableExistingOwnerUid()
             && emailMatchesExisting();
    }

    function validFreeUserCreate(uid) {
      return signedIn()
             && request.auth.uid == uid
             && requires(['uid', 'ownerUid', 'email'])
             && onlyIncoming([
               'uid',
               'ownerUid',
               'email',
               'email_lower',
               'subscription',
               'plan',
               'tier',
               'monthlyChatsLeft',
               'scansLeft',
               'referralsCount',
               'createdAt',
               'updatedAt',
               'lastReset',
               'Scanned',
               'Scaned',
               'gender',
               'displayName',
               'photoURL',
               'bestVersionPreview',
               'bestVersionPreviewUpdatedAt'
             ])
             && request.resource.data.uid == request.auth.uid
             && request.resource.data.ownerUid == request.auth.uid
             && emailMatchesIncoming()
             && (!hasIncoming('subscription') || request.resource.data.subscription == 'Free')
             && (!hasIncoming('plan') || request.resource.data.plan == 'free')
             && (!hasIncoming('tier') || request.resource.data.tier == 'free')
             && (!hasIncoming('scansLeft') || request.resource.data.scansLeft == 0)
             && (!hasIncoming('referralsCount') || request.resource.data.referralsCount == 0);
    }

    function preauthImageUploadFields() {
      return [
        'deviceID',
        'imageURL',
        'storagePath',
        'folder',
        'kind',
        'authType',
        'source',
        'status',
        'uploadedAt',
        'updatedAt',
        'originalImageURL',
        'generatedImageURL',
        'scanID',
        'sessionID',
        'generatedAt',
        'claimedByUid',
        'migratedAt'
      ];
    }

    function validPreauthImageUploadCreate(deviceId) {
      return !signedIn()
             && requires([
               'deviceID',
               'imageURL',
               'storagePath',
               'folder',
               'kind',
               'authType',
               'source',
               'status',
               'uploadedAt',
               'updatedAt'
             ])
             && onlyIncoming(preauthImageUploadFields())
             && request.resource.data.deviceID == deviceId
             && request.resource.data.imageURL is string
             && request.resource.data.storagePath == 'preauth/' + deviceId + '/best-version/face.jpg'
             && request.resource.data.folder == 'best-version'
             && request.resource.data.kind == 'face'
             && request.resource.data.authType == 'preauth'
             && request.resource.data.source == 'entry_onboarding_best_version'
             && request.resource.data.status == 'uploaded'
             && request.resource.data.uploadedAt == request.time
             && request.resource.data.updatedAt == request.time;
    }

    function preauthImageUploadIdentityImmutable() {
      return request.resource.data.deviceID == resource.data.deviceID
             && request.resource.data.imageURL == resource.data.imageURL
             && request.resource.data.storagePath == resource.data.storagePath
             && request.resource.data.folder == resource.data.folder
             && request.resource.data.kind == resource.data.kind
             && request.resource.data.authType == resource.data.authType
             && request.resource.data.source == resource.data.source
             && request.resource.data.uploadedAt == resource.data.uploadedAt;
    }

    function validPreauthImageGeneratedUpdate() {
      return !signedIn()
             && preauthImageUploadIdentityImmutable()
             && onlyChanged([
               'status',
               'originalImageURL',
               'generatedImageURL',
               'scanID',
               'sessionID',
               'generatedAt',
               'updatedAt'
             ])
             && request.resource.data.status == 'generated'
             && request.resource.data.originalImageURL is string
             && request.resource.data.generatedImageURL is string
             && request.resource.data.scanID is string
             && request.resource.data.sessionID is string
             && request.resource.data.generatedAt == request.time
             && request.resource.data.updatedAt == request.time;
    }

    function validPreauthImageMigratedUpdate() {
      return signedIn()
             && preauthImageUploadIdentityImmutable()
             && onlyChanged([
               'status',
               'claimedByUid',
               'migratedAt',
               'updatedAt'
             ])
             && request.resource.data.status == 'migrated'
             && request.resource.data.claimedByUid == request.auth.uid
             && request.resource.data.migratedAt == request.time
             && request.resource.data.updatedAt == request.time;
    }

    /* ========== Referral Guard ========== */

    function isReferralIncrementFor(uid) {
      return signedIn()
             && request.auth.uid != uid
             && exists(/databases/$(database)/documents/Referrals/$(request.auth.uid))
             && get(/databases/$(database)/documents/Referrals/$(request.auth.uid)).data.status == 'credited'
             && get(/databases/$(database)/documents/Referrals/$(request.auth.uid)).data.referrerId == uid
             && hasExisting('referralsCount')
             && hasIncoming('referralsCount')
             && request.resource.data.referralsCount == resource.data.referralsCount + 1
             && onlyChanged(['referralsCount']);
    }

    function isReferralDirectoryOwner() {
      return isOwnerExisting();
    }

    function routineDocumentOwnerExisting(routineId) {
      return signedIn()
             && (
               routineId == request.auth.uid
               || (
                 hasExisting('ownerUid')
                 && resource.data.ownerUid == request.auth.uid
               )
               || (
                 hasExisting('uid')
                 && resource.data.uid == request.auth.uid
               )
               || (
                 hasExisting('uuid')
                 && resource.data.uuid == request.auth.uid
               )
               || (
                 hasExisting('userId')
                 && resource.data.userId == request.auth.uid
               )
             );
    }

    function routineDocumentOwnerIncoming(routineId) {
      return signedIn()
             && routineId == request.auth.uid
             && (!hasIncoming('ownerUid') || request.resource.data.ownerUid == request.auth.uid)
             && (!hasIncoming('uid') || request.resource.data.uid == request.auth.uid)
             && (!hasIncoming('uuid') || request.resource.data.uuid == request.auth.uid)
             && (!hasIncoming('userId') || request.resource.data.userId == request.auth.uid);
    }

    function routineDocumentFields() {
      return [
        'id',
        'uid',
        'uuid',
        'userId',
        'ownerUid',
        'routineId',
        'routineType',
        'isActive',
        'glowupJson',
        'glowupFeatureScoresJson',
        'glowupRoutineSource',
        'glowupRoutineFingerprint',
        'glowupRoutineSummary',
        'glowupRoutineUpdatedAt',
        'glowupRoutineScanId',
        'skincareRoutine',
        'skincareRoutineUpdatedAt',
        'createdAt',
        'updatedAt'
      ];
    }

    function routineChildOwnerIncoming(routineId) {
      return signedIn()
             && routineId == request.auth.uid
             && (!hasIncoming('ownerUid') || request.resource.data.ownerUid == request.auth.uid)
             && (!hasIncoming('uid') || request.resource.data.uid == request.auth.uid)
             && (!hasIncoming('uuid') || request.resource.data.uuid == request.auth.uid)
             && (!hasIncoming('userId') || request.resource.data.userId == request.auth.uid);
    }

    function routineChildFields() {
      return [
        'id',
        'scanId',
        'userId',
        'uid',
        'uuid',
        'ownerUid',
        'title',
        'description',
        'category',
        'frequency',
        'priority',
        'linkedFeature',
        'triggerValue',
        'estimatedMinutes',
        'xpReward',
        'isActive',
        'isGeneratedFromScan',
        'completedDates',
        'currentStreak',
        'longestStreak',
        'lastCompletedDate',
        'createdAt',
        'updatedAt'
      ];
    }

    /* ========== Referral Directory ========== */

    match /ReferralDirectory/{code} {
      allow read: if true;

      allow create: if signedIn()
                    && requires(['ownerUid'])
                    && onlyIncoming([
                      'ownerUid',
                      'code',
                      'email_lower',
                      'displayName',
                      'createdAt',
                      'updatedAt'
                    ])
                    && request.resource.data.ownerUid == request.auth.uid
                    && (!hasIncoming('code') || request.resource.data.code == code);

      allow update: if isReferralDirectoryOwner()
                    && ownerImmutable()
                    && onlyChanged([
                      'email_lower',
                      'displayName',
                      'updatedAt'
                    ])
                    && (
                      !hasExisting('code')
                      || (
                        hasIncoming('code')
                        && request.resource.data.code == resource.data.code
                      )
                    );

      allow delete: if false;
    }

    /* ========== Users ========== */

    match /peptides/{peptideId} {
      allow read: if true;
      allow create, update, delete: if false;
    }

    match /bloodMarkerDefinitions/{markerId} {
      allow read: if signedIn();
      allow write: if false;
    }

    match /PreauthImageUploads/{deviceId} {
      allow get: if true;
      allow list: if false;
      allow create: if validPreauthImageUploadCreate(deviceId);
      allow update: if validPreauthImageGeneratedUpdate()
                    || validPreauthImageMigratedUpdate();
      allow delete: if false;
    }

    match /users/{uid} {
      allow read, write: if signedIn() && request.auth.uid == uid;

      // Legacy VoiceMaxxing path. Existing clients may read/delete it, but all
      // new writes use the snake-case schema below.
      match /voiceSessions/{sessionId} {
        allow read, delete: if signedIn() && request.auth.uid == uid;
        allow create, update: if false;
      }

      match /voice_sessions/{sessionId} {
        allow read, delete: if voiceOwner(uid);
        allow create, update: if voiceOwner(uid)
                              && request.resource.data.keys().hasOnly([
                                'id', 'userId', 'createdAt', 'durationSeconds', 'analysisVersion',
                                'recordingType', 'promptId', 'audioStoragePath', 'audioDeletedAt',
                                'metrics', 'qualityWarnings', 'coaching', 'coachingSummary',
                                'checkin', 'context', 'schemaVersion'
                              ])
                              && request.resource.data.id == sessionId
                              && request.resource.data.userId == uid
                              && request.resource.data.createdAt is timestamp
                              && request.resource.data.analysisVersion is string
                              && request.resource.data.schemaVersion == 4
                              && request.resource.data.durationSeconds is number
                              && request.resource.data.durationSeconds >= 2
                              && request.resource.data.durationSeconds <= 1800
                              && request.resource.data.recordingType in [
                                'baseline', 'standardPhrase', 'freeSpeech',
                                'sustainedVowel', 'pitchGlide', 'exercise'
                              ]
                              && validVoiceMetrics(request.resource.data.metrics)
                              && request.resource.data.qualityWarnings is list
                              && request.resource.data.qualityWarnings.size() <= 20
                              && validVoiceAudioPath(uid, sessionId, request.resource.data)
                              && validVoiceSessionContext(request.resource.data)
                              && validVoiceSessionCheckin(request.resource.data)
                              && (!('audioDeletedAt' in request.resource.data) || request.resource.data.audioDeletedAt is timestamp);
      }

      match /voice_profile/{profileId} {
        allow read, delete: if voiceOwner(uid) && profileId == 'current';
        allow create, update: if voiceOwner(uid) && profileId == 'current' && validVoiceProfile(uid);
      }

      match /voice_training_sessions/{trainingId} {
        allow read, delete: if voiceOwner(uid);
        allow create, update: if voiceOwner(uid)
          && request.resource.data.userId == uid && request.resource.data.id == trainingId
          && request.resource.data.startedAt is timestamp
          && (
            (request.resource.data.keys().hasOnly(['id', 'userId', 'exerciseId', 'startedAt',
              'completedAt', 'durationSeconds', 'completed'])
              && request.resource.data.exerciseId is string
              && (!('completedAt' in request.resource.data) || request.resource.data.completedAt is timestamp)
              && request.resource.data.durationSeconds is number
              && request.resource.data.durationSeconds >= 0 && request.resource.data.durationSeconds <= 7200
              && request.resource.data.completed is bool)
            ||
            (request.resource.data.keys().hasOnly(['id', 'userId', 'startedAt', 'completedAt',
              'plannedExerciseIds', 'completedExerciseIds', 'totalDurationSeconds',
              'preSessionCheckin', 'postSessionCheckin', 'practiceRecordingSessionId'])
              && request.resource.data.plannedExerciseIds is list
              && request.resource.data.plannedExerciseIds.size() <= 4
              && request.resource.data.completedExerciseIds is list
              && request.resource.data.completedExerciseIds.size() <= 4
              && request.resource.data.totalDurationSeconds is number
              && request.resource.data.totalDurationSeconds >= 0
              && request.resource.data.totalDurationSeconds <= 7200
              && validVoiceSafetyCheckin(request.resource.data.preSessionCheckin)
              && (!('completedAt' in request.resource.data) || request.resource.data.completedAt is timestamp)
              && (!('postSessionCheckin' in request.resource.data) || validVoiceSessionReflection(request.resource.data.postSessionCheckin))
              && (!('practiceRecordingSessionId' in request.resource.data) || request.resource.data.practiceRecordingSessionId is string))
          );
      }

      match /voice_goals/{goalId} {
        allow read, delete: if voiceOwner(uid);
        allow create, update: if voiceOwner(uid)
          && request.resource.data.keys().hasOnly(['id', 'userId', 'createdAt', 'title',
            'metric', 'targetDirection', 'isActive'])
          && request.resource.data.userId == uid && request.resource.data.id == goalId
          && request.resource.data.createdAt is timestamp && request.resource.data.title is string
          && request.resource.data.metric is string
          && request.resource.data.targetDirection in ['increase', 'decrease', 'maintain', 'consistency']
          && request.resource.data.isActive is bool;
      }

      match /voice_checkins/{checkinId} {
        allow read, delete: if voiceOwner(uid);
        allow create, update: if voiceOwner(uid)
          && request.resource.data.keys().hasOnly(['id', 'userId', 'createdAt', 'sessionId',
            'comfortScore', 'strainScore', 'hoarseness', 'pain'])
          && request.resource.data.userId == uid && request.resource.data.id == checkinId
          && request.resource.data.createdAt is timestamp
          && optionalVoiceNumber(request.resource.data, 'comfortScore', 1, 5)
          && optionalVoiceNumber(request.resource.data, 'strainScore', 0, 5)
          && request.resource.data.hoarseness is bool && request.resource.data.pain is bool;
      }

      match /voice_achievements/{achievementId} {
        allow read, delete: if voiceOwner(uid);
        allow create, update: if voiceOwner(uid)
          && request.resource.data.keys().hasOnly(['id', 'userId', 'achievementId', 'earnedAt'])
          && request.resource.data.userId == uid && request.resource.data.id == achievementId
          && request.resource.data.achievementId is string
          && request.resource.data.earnedAt is timestamp;
      }

      match /protocols/{protocolId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /logs/{logId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /inventory/{itemId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /reminders/{reminderId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /settings/{settingId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /bloodTests/{bloodTestId} {
        allow read, delete: if signedIn() && request.auth.uid == uid;
        allow create, update: if signedIn()
                              && request.auth.uid == uid
                              && isValidBloodTestFor(uid);
      }

      match /levelModels/{modelId} {
        allow read, delete: if signedIn() && request.auth.uid == uid;
        allow create, update: if signedIn()
                              && request.auth.uid == uid
                              && isValidLevelModelFor(uid);
      }
    }

    match /Users/{uid} {
      allow read: if signedIn() && request.auth.uid == uid;

      allow create: if validFreeUserCreate(uid);

      allow update: if signedIn()
                    && request.auth.uid == uid
                    && planImmutable()
                    && ownerImmutable()
                    && emailImmutable()
                    && referralsCountImmutable();

      allow update: if isReferralIncrementFor(uid);

      allow delete: if false;

      match /profile/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /settings/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /private/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        // ratingsProfile is server authoritative; other existing private docs
        // retain their current owner-write behaviour.
        allow write: if signedIn()
                     && request.auth.uid == uid
                     && doc != 'ratingsProfile';
      }

      match /daily/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /hydration/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /hydrationLogs/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /badges/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /FacialTraining/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /routineTasks/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create, update: if signedIn()
                              && request.auth.uid == uid
                              && onlyIncoming(routineChildFields())
                              && routineChildOwnerIncoming(uid);
        allow delete: if false;
      }

      match /routineRecommendations/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create, update: if signedIn()
                              && request.auth.uid == uid
                              && onlyIncoming(routineChildFields())
                              && routineChildOwnerIncoming(uid);
        allow delete: if false;
      }
    }

    /* ========== Routines ========== */

    match /Routines/{uid} {
      allow read: if routineDocumentOwnerExisting(uid);

      allow create: if routineDocumentOwnerIncoming(uid)
                    && onlyIncoming(routineDocumentFields());

      allow update: if routineDocumentOwnerExisting(uid)
                    && routineDocumentOwnerIncoming(uid)
                    && onlyChanged(routineDocumentFields());

      allow delete: if false;

      match /routineTasks/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;

        allow create: if routineChildOwnerIncoming(uid)
                      && onlyIncoming(routineChildFields());

        allow update: if signedIn()
                      && request.auth.uid == uid
                      && routineChildOwnerIncoming(uid)
                      && onlyChanged(routineChildFields());

        allow delete: if false;
      }

      match /routineRecommendations/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;

        allow create: if routineChildOwnerIncoming(uid)
                      && onlyIncoming(routineChildFields());

        allow update: if signedIn()
                      && request.auth.uid == uid
                      && routineChildOwnerIncoming(uid)
                      && onlyChanged(routineChildFields());

        allow delete: if false;
      }
    }

    /* ========== Scans ========== */

    match /Scans/{id} {
      allow read: if isOwnerExisting()
                  || isLegacyEmailOwnerExisting();

      // The scan backend can continue to write through the Admin SDK. The iOS
      // client may also archive a completed private scan for its signed-in
      // owner, including compatibility aliases used by older app versions.
      allow create: if isOwnerIncoming()
                    && request.resource.data.id == id
                    && request.resource.data.recordType == 'scan'
                    && request.resource.data.createdAt is timestamp
                    && request.resource.data.updatedAt is timestamp
                    && request.resource.data.jsonData is map;

      allow update: if (
                      isOwnerExisting()
                      || isLegacyEmailOwnerExisting()
                    )
                    && isOwnerIncoming()
                    && ownerImmutableOrLegacyBackfill()
                    && request.resource.data.id == id
                    && request.resource.data.recordType == 'scan'
                    && request.resource.data.createdAt is timestamp
                    && request.resource.data.updatedAt is timestamp
                    && request.resource.data.jsonData is map;

      allow delete: if isOwnerExisting()
                    || isLegacyEmailOwnerExisting();
    }

    /* ========== Mog Battles ========== */

    match /MogBattles/{id} {
      allow read: if isOwnerExisting();

      allow create: if isOwnerIncoming()
                    && request.resource.data.recordType == 'mog-battle'
                    && request.resource.data.createdAt is timestamp
                    && request.resource.data.updatedAt is timestamp
                    && request.resource.data.result is map;

      allow update: if isOwnerExisting()
                    && isOwnerIncoming()
                    && ownerImmutable()
                    && request.resource.data.recordType == 'mog-battle'
                    && request.resource.data.createdAt is timestamp
                    && request.resource.data.updatedAt is timestamp
                    && request.resource.data.result is map;

      allow delete: if isOwnerExisting();
    }

    /* ========== Ratings ========== */

    match /Ratings/{id} {
      allow read: if isOwnerExisting();

      allow create: if isOwnerIncoming();

      allow update: if isOwnerExisting()
                    && ownerImmutable();

      allow delete: if isOwnerExisting();
    }

    /* ========== Referrals ========== */

    match /Referrals/{id} {
      allow get: if signedIn() && request.auth.uid == id;

      allow read: if (
                    hasExisting('public')
                    && resource.data.public == true
                  )
                  || (
                    signedIn()
                    && hasExisting('referredId')
                    && resource.data.referredId == request.auth.uid
                  )
                  || (
                    signedIn()
                    && hasExisting('referrerId')
                    && resource.data.referrerId == request.auth.uid
                  );

      allow create: if signedIn()
                    && id == request.auth.uid
                    && requires(['referredId'])
                    && onlyIncoming([
                      'referredId',
                      'status',
                      'public',
                      'createdAt',
                      'updatedAt'
                    ])
                    && request.resource.data.referredId == request.auth.uid
                    && (!hasIncoming('status') || request.resource.data.status == 'self')
                    && (!hasIncoming('public') || request.resource.data.public == false);

      allow update: if signedIn()
                    && id == request.auth.uid
                    && hasExisting('status')
                    && resource.data.status == 'self'
                    && (!hasExisting('referrerId') || resource.data.referrerId == null)
                    && hasExisting('referredId')
                    && resource.data.referredId == request.auth.uid
                    && hasIncoming('referredId')
                    && request.resource.data.referredId == resource.data.referredId
                    && hasIncoming('status')
                    && request.resource.data.status == 'credited'
                    && hasIncoming('referrerId')
                    && request.resource.data.referrerId is string
                    && request.resource.data.referrerId != request.auth.uid
                    && onlyChanged([
                      'status',
                      'referrerId',
                      'creditedAt',
                      'updatedAt'
                    ]);

      allow delete: if false;
    }

    /* ========== AIscend Challenge ========== */

    function challengeParticipantFields() {
      return [
        'uid',
        'email',
        'displayName',
        'photoURL',
        'isPremium',
        'totalPoints',
        'xpPoints',
        'referralPoints',
        'streakPoints',
        'routinePoints',
        'scanPoints',
        'currentStreak',
        'longestStreak',
        'referralCount',
        'premiumReferralCount',
        'routinesCompleted',
        'scansCompleted',
        'progressPhotosUploaded',
        'rank',
        'joinedAt',
        'updatedAt',
        'eligibleForReward',
        'verificationStatus'
      ];
    }

    function challengeEventTypes() {
      return [
        'routine_completed',
        'full_day_completed',
        'streak_3',
        'streak_7',
        'streak_14',
        'streak_30',
        'referral_signup',
        'referral_premium',
        'weekly_scan_completed',
        'progress_photo_uploaded',
        'streak_freeze_used'
      ];
    }

    function isOwnChallengeParticipant(uid) {
      return signedIn()
             && request.auth.uid == uid
             && hasIncoming('uid')
             && request.resource.data.uid == request.auth.uid
             && request.resource.data.keys().hasOnly(challengeParticipantFields())
             && (!hasIncoming('eligibleForReward') || request.resource.data.eligibleForReward == false)
             && (!hasIncoming('verificationStatus') || request.resource.data.verificationStatus in ['pending', 'client_pending']);
    }

    match /challenges/{challengeId} {
      allow read: if signedIn();
      allow write: if false;

      match /participants/{uid} {
        allow read: if signedIn();
        allow create, update: if isOwnChallengeParticipant(uid);
        allow delete: if false;
      }
    }

    match /challengeEvents/{eventId} {
      allow read: if signedIn()
                  && hasExisting('uid')
                  && resource.data.uid == request.auth.uid;

      allow create: if signedIn()
                    && request.resource.data.keys().hasOnly([
                      'uid',
                      'eventType',
                      'points',
                      'challengeId',
                      'metadata',
                      'createdAt'
                    ])
                    && request.resource.data.uid == request.auth.uid
                    && request.resource.data.challengeId == 'current_month'
                    && request.resource.data.eventType in challengeEventTypes()
                    && request.resource.data.points is int
                    && request.resource.data.points >= 0
                    && request.resource.data.metadata is map
                    && eventId.matches('^' + request.auth.uid + '_current_month_[A-Za-z0-9_]+_.+');

      allow update, delete: if false;
    }

    /* ========== Chatbot Chats ========== */

    /* ========== Community Ratings ========== */

    // Sanitized projection only. Images are delivered by short-lived signed URLs.
    match /publicRatingSubmissions/{submissionId} {
      allow read: if signedIn() && resource.data.status == 'active';
      allow write: if false;
    }

    match /ratingLeaderboardEntries/{entryId} {
      allow read: if signedIn();
      allow write: if false;
    }

    match /ratingLeaderboardSnapshots/{snapshotId} {
      allow read: if signedIn();
      allow write: if false;
    }

    // All source, moderation, vote, comparison, integrity and audit documents
    // are backend-only. Reports are created through the authenticated API.
    match /ratingSubmissions/{submissionId} {
      allow read, write: if false;
      match /ratingHistory/{eventId} { allow read, write: if false; }
      match /photoHistory/{photoId} { allow read, write: if false; }
    }
    match /ratingComparisons/{comparisonId} { allow read, write: if false; }
    match /ratingVotes/{voteId} { allow read, write: if false; }
    match /ratingReports/{reportId} { allow read, write: if false; }
    match /ratingBlocks/{blockId} { allow read, write: if false; }
    match /ratingPools/{poolId} { allow read, write: if false; }
    match /ratingModerationQueue/{queueId} { allow read, write: if false; }
    match /ratingAuditEvents/{eventId} { allow read, write: if false; }
    match /ratingIdempotency/{keyId} { allow read, write: if false; }
    match /ratingOperationalMetrics/{metricId} { allow read, write: if false; }
    match /ratingMetricUniqueVoters/{metricId} { allow read, write: if false; }
    match /ratingExposureMetrics/{metricId} { allow read, write: if false; }
    match /ratingActiveOwners/{uid} { allow read, write: if false; }

    // Direct-Firestore Ratings profile and battle flow. Profile owners may
    // manage their photo and record choices, but cannot directly edit Elo.
    // Candidate Elo changes must be tied to a comparison created atomically.
    function ratingCount(data, field) {
      return field in data && data[field] is int ? data[field] : 0;
    }

    function validRatingsLeague(value) {
      return value in ['bronze', 'silver', 'gold', 'platinum', 'diamond', 'elite'];
    }

    function ratingsLeagueForElo(elo) {
      return elo < 900
             ? 'bronze'
             : (elo < 1050
                ? 'silver'
                : (elo < 1200
                   ? 'gold'
                   : (elo < 1350
                      ? 'platinum'
                      : (elo < 1500 ? 'diamond' : 'elite'))));
    }

    function ratingsComparisonAfter(comparisonId) {
      return getAfter(/databases/$(database)/documents/ratingsComparisons/$(comparisonId)).data;
    }

    function validCandidateEloUpdate(uid) {
      let comparison = ratingsComparisonAfter(request.resource.data.lastComparisonId);
      let isWinner = comparison.winnerUserId == uid;
      let isLoser = comparison.loserUserId == uid;
      let sameWeeklyPeriod = 'weeklyPeriodId' in resource.data
                             && request.resource.data.weeklyPeriodId
                                == resource.data.weeklyPeriodId;
      let weeklyWinsBefore = sameWeeklyPeriod
                             ? ratingCount(resource.data, 'weeklyWins')
                             : 0;
      let weeklyLossesBefore = sameWeeklyPeriod
                               ? ratingCount(resource.data, 'weeklyLosses')
                               : 0;
      let weeklyEloBefore = sameWeeklyPeriod
                            ? ratingCount(resource.data, 'weeklyEloChange')
                            : 0;
      let eloDelta = request.resource.data.elo - resource.data.elo;
      return signedIn()
             && request.auth.uid != uid
             && request.resource.data.diff(resource.data).affectedKeys().hasOnly([
               'elo', 'league', 'comparisonsReceivedCount', 'receivedRatingCount',
               'winsCount', 'lossesCount', 'wins', 'losses', 'weeklyPeriodId',
               'weeklyWins', 'weeklyLosses', 'weeklyEloChange',
               'lastComparisonId', 'lastComparedAt', 'updatedAt'
             ])
             && request.resource.data.elo is int
             && request.resource.data.elo >= 100
             && request.resource.data.elo >= resource.data.elo - 40
             && request.resource.data.elo <= resource.data.elo + 40
             && validRatingsLeague(request.resource.data.league)
             && request.resource.data.league == ratingsLeagueForElo(request.resource.data.elo)
             && request.resource.data.comparisonsReceivedCount
                  == ratingCount(resource.data, 'comparisonsReceivedCount') + 1
             && request.resource.data.receivedRatingCount
                  == ratingCount(resource.data, 'receivedRatingCount') + 1
             && request.resource.data.winsCount
                  == ratingCount(resource.data, 'winsCount') + (isWinner ? 1 : 0)
             && request.resource.data.lossesCount
                  == ratingCount(resource.data, 'lossesCount') + (isLoser ? 1 : 0)
             && request.resource.data.wins
                  == ratingCount(resource.data, 'wins') + (isWinner ? 1 : 0)
             && request.resource.data.losses
                  == ratingCount(resource.data, 'losses') + (isLoser ? 1 : 0)
             && request.resource.data.weeklyPeriodId is string
             && request.resource.data.weeklyPeriodId.matches('^[0-9]{4}-W[0-9]{2}$')
             && request.resource.data.weeklyWins
                  == weeklyWinsBefore + (isWinner ? 1 : 0)
             && request.resource.data.weeklyLosses
                  == weeklyLossesBefore + (isLoser ? 1 : 0)
             && request.resource.data.weeklyEloChange == weeklyEloBefore + eloDelta
             && comparison.status == 'accepted'
             && comparison.affectedElo == true
             && comparison.raterUserId == request.auth.uid
             && (isWinner || isLoser)
             && (
               (isWinner
                && comparison.winnerEloBefore == resource.data.elo
                && comparison.winnerEloAfter == request.resource.data.elo)
               ||
               (isLoser
                && comparison.loserEloBefore == resource.data.elo
                && comparison.loserEloAfter == request.resource.data.elo)
             );
    }

    function validOwnerRatingsProfileUpdate(uid) {
      let changed = request.resource.data.diff(resource.data).affectedKeys();
      let photoFields = [
        'userId', 'activePhotoId', 'activePhotoStoragePath', 'activePhotoURL',
        'activePhotoContentHash', 'photoValidationStatus', 'photoValidation',
        'photoUpdatedAt', 'nextPhotoChangeAt', 'eligibleForRatings', 'isActive',
        'cooldownCheckedAt', 'updatedAt', 'displayName', 'elo', 'league',
        'comparisonsReceivedCount', 'receivedRatingCount', 'winsCount',
        'lossesCount', 'wins', 'losses', 'ratingsGivenCount',
        'weeklyPeriodId', 'weeklyWins', 'weeklyLosses', 'weeklyEloChange'
      ];
      let choiceFields = [
        'ratingsGivenCount', 'lastRatingGivenComparisonId',
        'lastRatingGivenAt', 'updatedAt'
      ];
      let isChoiceUpdate = changed.hasOnly(choiceFields)
                           && request.resource.data.ratingsGivenCount
                                == ratingCount(resource.data, 'ratingsGivenCount') + 1
                           && ratingsComparisonAfter(
                                request.resource.data.lastRatingGivenComparisonId
                              ).raterUserId == uid;
      let initializesElo = !('elo' in resource.data)
                           && request.resource.data.elo == 1000
                           && request.resource.data.league == 'silver'
                           && request.resource.data.comparisonsReceivedCount == 0
                           && request.resource.data.receivedRatingCount == 0
                           && request.resource.data.winsCount == 0
                           && request.resource.data.lossesCount == 0
                           && request.resource.data.wins == 0
                           && request.resource.data.losses == 0
                           && request.resource.data.weeklyWins == 0
                           && request.resource.data.weeklyLosses == 0
                           && request.resource.data.weeklyEloChange == 0;
      let keepsElo = !changed.hasAny([
        'elo', 'league', 'comparisonsReceivedCount', 'receivedRatingCount',
        'winsCount', 'lossesCount', 'wins', 'losses', 'weeklyPeriodId',
        'weeklyWins', 'weeklyLosses', 'weeklyEloChange'
      ]);
      let respectsCooldown = !changed.hasAny(['activePhotoId'])
                             || !('nextPhotoChangeAt' in resource.data)
                             || resource.data.nextPhotoChangeAt <= request.time;
      return request.auth.uid == uid
             && request.resource.data.userId == uid
             && (
               isChoiceUpdate
               ||
               (
                 changed.hasOnly(photoFields)
                 && (keepsElo || initializesElo)
                 && respectsCooldown
               )
             );
    }

    function validRatingsComparisonCreate(comparisonId) {
      let data = request.resource.data;
      let left = get(/databases/$(database)/documents/ratingsProfiles/$(data.leftUserId)).data;
      let right = get(/databases/$(database)/documents/ratingsProfiles/$(data.rightUserId)).data;
      return signedIn()
             && data.comparisonId == comparisonId
             && data.raterUserId == request.auth.uid
             && data.leftUserId != data.rightUserId
             && data.leftUserId != request.auth.uid
             && data.rightUserId != request.auth.uid
             && (
               data.status == 'rejected'
               ||
               (
                 data.selectedUserId in [data.leftUserId, data.rightUserId]
                 && data.selectedSide in ['left', 'right']
               )
             )
             && data.responseDurationMilliseconds is int
             && data.responseDurationMilliseconds >= 0
             && data.status in ['accepted', 'rejected']
             && data.affectedElo is bool
             && data.abuseFlags is list
             && data.abuseFlags.size() <= 12
             && (
               data.status == 'rejected'
               ||
               (
                 left.eligibleForRatings == true
                 && right.eligibleForRatings == true
                 && left.isActive == true
                 && right.isActive == true
                 && left.activePhotoId == data.leftPhotoId
                 && right.activePhotoId == data.rightPhotoId
               )
             );
    }

    function validRatingSessionWrite(uid, sessionId) {
      let data = request.resource.data;
      return signedIn()
             && request.auth.uid == uid
             && data.userId == uid
             && data.sessionId == sessionId
             && (!('ratingCount' in data) || (data.ratingCount is int && data.ratingCount >= 0))
             && (!('dailyRatingCount' in data)
                 || (data.dailyRatingCount is int && data.dailyRatingCount >= 0))
             && (!('recentActionTimestamps' in data)
                 || (data.recentActionTimestamps is list
                     && data.recentActionTimestamps.size() <= 60))
             && (!('leftSelectionCount' in data)
                 || (data.leftSelectionCount is int && data.leftSelectionCount >= 0))
             && (!('rightSelectionCount' in data)
                 || (data.rightSelectionCount is int && data.rightSelectionCount >= 0))
             && (!('sameDirectionStreak' in data)
                 || (data.sameDirectionStreak is int && data.sameDirectionStreak >= 0))
             && (!('alternatingPatternCount' in data)
                 || (data.alternatingPatternCount is int && data.alternatingPatternCount >= 0))
             && (!('suspicionScore' in data)
                 || (data.suspicionScore is number
                     && data.suspicionScore >= 0
                     && data.suspicionScore <= 10000));
    }

    match /ratingsProfiles/{uid} {
      allow get, list: if signedIn()
                       && (
                         request.auth.uid == uid
                         || (resource.data.eligibleForRatings == true
                             && resource.data.isActive == true)
                       );
      allow create: if signedIn()
                    && request.auth.uid == uid
                    && request.resource.data.userId == uid
                    && (!('elo' in request.resource.data)
                        || (request.resource.data.elo == 1000
                            && request.resource.data.league == 'silver'));
      allow update: if signedIn()
                    && (validOwnerRatingsProfileUpdate(uid) || validCandidateEloUpdate(uid));
      allow delete: if false;

      match /choices/{comparisonId} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if signedIn()
                      && request.auth.uid == uid
                      && request.resource.data.comparisonId == comparisonId
                      && request.resource.data.raterUserId == uid
                      && ratingsComparisonAfter(comparisonId).status == 'accepted';
        allow update, delete: if false;
      }

      match /pairHistory/{pairKey} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create, update: if signedIn()
                              && request.auth.uid == uid
                              && request.resource.data.pairKey == pairKey;
        allow delete: if false;
      }

      match /weeklyStats/{weekKey} {
        allow read, write: if false;
      }

      match /ratingSessions/{sessionId} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create, update: if validRatingSessionWrite(uid, sessionId);
        allow delete: if false;
      }
    }

    match /ratingsPhotos/{photoId} {
      allow read: if signedIn()
                  && resource.data.userId == request.auth.uid;
      allow create: if signedIn()
                    && request.resource.data.userId == request.auth.uid
                    && request.resource.data.id == photoId;
      allow update: if signedIn()
                    && resource.data.userId == request.auth.uid
                    && request.resource.data.userId == resource.data.userId;
      allow delete: if false;
    }

    match /ratingsComparisons/{comparisonId} {
      allow read: if signedIn()
                  && resource.data.raterUserId == request.auth.uid;
      allow create: if validRatingsComparisonCreate(comparisonId);
      allow update: if signedIn()
                    && resource.data.raterUserId == request.auth.uid
                    && request.resource.data.diff(resource.data).affectedKeys().hasOnly([
                      'lastRejectedAttemptAt', 'abuseSignals', 'rejectedAttemptCount'
                    ]);
      allow delete: if false;
    }

    match /ratingsRateLimits/{uid} {
      allow read, write: if false;
    }

    match /CHATBOT_CHATS/{chatId} {
      allow read: if isOwnerExisting()
                  || (
                    signedIn()
                    && hasExisting('participantUids')
                    && request.auth.uid in resource.data.participantUids
                  )
                  || isLegacyEmailOwnerExisting();

      allow create: if signedIn()
                    && (
                      isOwnerIncoming()
                      || (
                        hasIncoming('participantUids')
                        && request.auth.uid in request.resource.data.participantUids
                      )
                    );

      allow update: if (
                      isOwnerExisting()
                      || (
                        signedIn()
                        && hasExisting('participantUids')
                        && request.auth.uid in resource.data.participantUids
                      )
                      || isLegacyEmailOwnerExisting()
                    )
                    && ownerImmutableOrLegacyBackfill()
                    && emailImmutable()
                    && participantsImmutable();

      allow delete: if isOwnerExisting()
                    || (
                      signedIn()
                      && hasExisting('participantUids')
                      && request.auth.uid in resource.data.participantUids
                    )
                    || isLegacyEmailOwnerExisting();
    }

    /* ========== Default Deny ========== */

    match /{document=**} {
      allow read, write: if false;
    }
  }
}
