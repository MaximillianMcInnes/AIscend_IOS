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

    function growthOwnerIncoming(uid) {
      return signedIn()
             && request.auth.uid == uid
             && request.resource.data.userId == uid
             && request.resource.data.ownerUid == uid;
    }

    function growthOwnerExisting(uid) {
      return signedIn()
             && request.auth.uid == uid
             && resource.data.userId == uid
             && resource.data.ownerUid == uid;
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

    // Fields only the Admin SDK (subscription webhooks, verify endpoint, Stripe,
    // RevenueCat, quota services) may write on Users/{uid}. Clients may read
    // them but may never add, remove, or change one.
    function serverOwnedUserFields() {
      return [
        'subscriptionSource',
        'entitlements',
        'apple',
        'billing',
        'revenueCat',
        'stripeCustomerId',
        'stripeCustomerID',
        'stripeSubscriptionId',
        'stripeSubscriptionID',
        'stripePriceId',
        'stripeStatus',
        'scansLeft',
        'monthlyChatsLeft',
        'role',
        'roles',
        'admin',
        'isAdmin',
        'customClaims',
        // Read as premium/quota by backend/scan_jobs.py, PremiumAccessManager
        // and the chat quota parser (AIscendChatRepository.normalizeQuota).
        'entitlement',
        'ScansLeft',
        'MonthlyChatsLeft',
        'subscriptionTransferredTo',
        'planType',
        'pro',
        'trialing',
        'chatLimit',
        'chatLimitRemaining',
        'monthlyChatLimit',
        'monthlyChatsUsed',
        'monthlyLimit',
        'monthlyRemainingChats',
        'remainingChats',
        'remaining',
        'usedChats',
        'chatCount',
        'chatUsage',
        'trialAvailable',
        'trialEligible',
        'eligibleForTrial'
      ];
    }

    function planImmutable() {
      // Admin SDK and the verified Apple-subscription backend bypass these
      // rules. Clients may read these compatibility aliases but may never add,
      // remove, or change one to manufacture an entitlement.
      return !request.resource.data.diff(resource.data).affectedKeys().hasAny(serverOwnedUserFields())
             && !request.resource.data.diff(resource.data).affectedKeys().hasAny([
        'plan',
        'subscription',
        'tier',
        'subscriptionStatus',
        'premiumUntil',
        'premiumExpiresAt',
        'subscriptionExpiresAt',
        'expiresAt',
        'expirationDate',
        'lifetimePremium',
        'isPremium',
        'premium',
        'paid',
        'hasPremium',
        'entitlementSource',
        'lastPurchaseAt',
        'premiumProductID',
        'productID',
        'appleProductID',
        'storeKitProductID',
        'premiumTransactionID',
        'transactionID',
        'appleTransactionID',
        'premiumOriginalTransactionID',
        'originalTransactionID',
        'appleOriginalTransactionID'
      ]);
    }

    function referralsCountImmutable() {
      return hasExisting('referralsCount') == hasIncoming('referralsCount')
             && (
               !hasExisting('referralsCount')
               || request.resource.data.referralsCount == resource.data.referralsCount
             );
    }

    function validSkinScanWrite(uid, scanId) {
      return signedIn()
             && request.auth.uid == uid
             && requires([
               'scanID',
               'userUID',
               'ownerUid',
               'schemaVersion',
               'createdAt',
               'updatedAt',
               'metrics',
               'faceRegionResults',
               'warnings',
               'modelVersions'
             ])
             && onlyIncoming([
               'scanID',
               'userUID',
               'ownerUid',
               'schemaVersion',
               'createdAt',
               'updatedAt',
               'originalImageURL',
               'improvedImageURL',
               'metrics',
               'skinType',
               'estimatedSkinAge',
               'faceRegionResults',
               'warnings',
               'modelVersions',
               'processingVersion',
               'processingTimeMilliseconds',
               'appVersion',
               'source',
               'captureType'
             ])
             && request.resource.data.scanID == scanId
             && request.resource.data.userUID == uid
             && request.resource.data.ownerUid == uid
             && request.resource.data.schemaVersion == 1
             && request.resource.data.createdAt is timestamp
             && request.resource.data.updatedAt is timestamp
             && request.resource.data.metrics is list
             && request.resource.data.metrics.size() <= 100
             && request.resource.data.faceRegionResults is list
             && request.resource.data.faceRegionResults.size() <= 50
             && request.resource.data.warnings is list
             && request.resource.data.warnings.size() <= 100
             && request.resource.data.modelVersions is map
             && (!hasIncoming('originalImageURL') || request.resource.data.originalImageURL is string)
             && (!hasIncoming('improvedImageURL') || request.resource.data.improvedImageURL is string)
             && (!hasIncoming('skinType') || request.resource.data.skinType is map)
             && (!hasIncoming('estimatedSkinAge') || request.resource.data.estimatedSkinAge is number)
             && (!hasIncoming('processingVersion') || request.resource.data.processingVersion is string)
             && (!hasIncoming('processingTimeMilliseconds') || request.resource.data.processingTimeMilliseconds is number)
             && (!hasIncoming('appVersion') || request.resource.data.appVersion is string)
             && (!hasIncoming('source') || request.resource.data.source is string)
             && (!hasIncoming('captureType') || request.resource.data.captureType is string);
    }

    function validAppFeedbackCreate(uid) {
      return signedIn()
             && request.auth.uid == uid
             && requires([
               'score',
               'source',
               'appVersion',
               'appBuild',
               'operatingSystemVersion',
               'localeIdentifier',
               'clientCreatedAt',
               'serverCreatedAt',
               'schemaVersion'
             ])
             && onlyIncoming([
               'score',
               'category',
               'message',
               'source',
               'appVersion',
               'appBuild',
               'operatingSystemVersion',
               'localeIdentifier',
               'clientCreatedAt',
               'serverCreatedAt',
               'schemaVersion'
             ])
             && request.resource.data.score is int
             && request.resource.data.score >= 1
             && request.resource.data.score <= 5
             && request.resource.data.source == 'meaningful_action'
             && request.resource.data.appVersion is string
             && request.resource.data.appVersion.size() > 0
             && request.resource.data.appVersion.size() <= 40
             && request.resource.data.appBuild is string
             && request.resource.data.appBuild.size() > 0
             && request.resource.data.appBuild.size() <= 40
             && request.resource.data.operatingSystemVersion is string
             && request.resource.data.operatingSystemVersion.size() > 0
             && request.resource.data.operatingSystemVersion.size() <= 160
             && request.resource.data.localeIdentifier is string
             && request.resource.data.localeIdentifier.size() > 0
             && request.resource.data.localeIdentifier.size() <= 100
             && request.resource.data.clientCreatedAt is timestamp
             && request.resource.data.serverCreatedAt is timestamp
             && request.resource.data.serverCreatedAt == request.time
             && request.resource.data.schemaVersion == 1
             && (!hasIncoming('category')
                 || request.resource.data.category in [
                   'app_problem',
                   'inaccurate_result_or_advice',
                   'confusing_experience',
                   'premium_or_billing',
                   'privacy_or_safety',
                   'other'
                 ])
             && (!hasIncoming('message')
                 || (request.resource.data.message is string
                     && request.resource.data.message.size() <= 1000))
             && (request.resource.data.score >= 4
                 || (hasIncoming('category')
                     && hasIncoming('message')
                     && request.resource.data.message.size() >= 10));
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
             // Older builds seeded the free monthly chat allowance (1); never more.
             && (!hasIncoming('monthlyChatsLeft')
                 || (request.resource.data.monthlyChatsLeft is int
                     && request.resource.data.monthlyChatsLeft >= 0
                     && request.resource.data.monthlyChatsLeft <= 1))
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
      // Codes resolve by exact lookup. Listing would let anyone scrape every
      // owner's email_lower/displayName, so only an owner may query their own.
      allow get: if true;
      allow list: if signedIn()
                  && resource.data.ownerUid == request.auth.uid;

      allow create: if signedIn()
                    && requires(['ownerUid'])
                    && onlyIncoming([
                      'ownerUid',
                      'code',
                      'displayName',
                      'createdAt',
                      'updatedAt'
                    ])
                    && request.resource.data.ownerUid == request.auth.uid
                    && (!hasIncoming('code') || request.resource.data.code == code);

      allow update: if isReferralDirectoryOwner()
                    && ownerImmutable()
                    && onlyChanged([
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

      match /metrics/{metricId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /documents/{documentId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /journal_entries/{entryId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /bloodwork_results/{resultId} {
        allow read, write: if signedIn() && request.auth.uid == uid;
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

      // Skin Labs stores private analysis history below the capitalized Users
      // collection. Parent-document permissions do not apply to subcollections.
      match /skinScans/{scanId} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if validSkinScanWrite(uid, scanId);
        allow update: if validSkinScanWrite(uid, scanId)
                      && request.resource.data.createdAt == resource.data.createdAt;
        allow delete: if signedIn() && request.auth.uid == uid;
      }

      match /feedback/{feedbackId} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if validAppFeedbackCreate(uid);
        allow update, delete: if false;
      }

      match /profile/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /settings/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      // Owner-only copies of on-device stores (AccountBackup.swift): one doc per
      // store, holding the store's own JSON as bytes.
      match /localBackups/{kind} {
        allow read, delete: if signedIn() && request.auth.uid == uid;
        allow create, update: if signedIn()
                              && request.auth.uid == uid
                              && kind in ['sleepLog', 'careRoutine', 'supplements', 'learnProgress', 'todayPlan', 'knowledgeTasks', 'facialTraining', 'skinCareSessions']
                              && onlyIncoming(['payload', 'schemaVersion', 'updatedAt'])
                              && requires(['payload', 'schemaVersion', 'updatedAt'])
                              && request.resource.data.payload is bytes
                              && request.resource.data.payload.size() <= 500000
                              && request.resource.data.schemaVersion is int
                              && request.resource.data.updatedAt == request.time;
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

      match /dailyCheckIn/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /dailyCheckIns/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /dailyPhotos/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      match /analyticsSummary/{doc} {
        allow read, write: if signedIn() && request.auth.uid == uid;
      }

      // AIscend Growth System. The profile remains in the established profile
      // subcollection above; actions and plans are bounded documents, while
      // completions and progress events are append-only during normal use.
      match /growthActions/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if growthOwnerExisting(uid)
                      && growthOwnerIncoming(uid)
                      && request.resource.data.userId == resource.data.userId
                      && request.resource.data.ownerUid == resource.data.ownerUid;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthPlans/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if growthOwnerExisting(uid)
                      && growthOwnerIncoming(uid)
                      && request.resource.data.userId == resource.data.userId
                      && request.resource.data.ownerUid == resource.data.ownerUid;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthActionCompletions/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if false;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthProgressEvents/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if false;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthHabitPlans/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if growthOwnerExisting(uid)
                      && growthOwnerIncoming(uid)
                      && request.resource.data.userId == resource.data.userId
                      && request.resource.data.ownerUid == resource.data.ownerUid;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthHabitOpportunities/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if growthOwnerExisting(uid)
                      && growthOwnerIncoming(uid)
                      && request.resource.data.userId == resource.data.userId
                      && request.resource.data.ownerUid == resource.data.ownerUid;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthAutomaticityCheckIns/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if false;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthWeeklyReports/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if false;
        allow delete: if growthOwnerExisting(uid);
      }

      match /growthNotificationDecisions/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if false;
        allow delete: if growthOwnerExisting(uid);
      }

      // XP events are canonical, append-only awards. The client may create an
      // idempotent event while offline; confirmed totals are reconciled from
      // the server profile and never incremented again during local refresh.
      match /growthXPEvents/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;
        allow create: if growthOwnerIncoming(uid);
        allow update: if false;
        allow delete: if growthOwnerExisting(uid);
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

    // Ascend Together membership and rate limits are server authoritative.
    // Admin SDK writes bypass these rules; clients can only read documents in
    // which they are explicit members and cannot accept invites or mutate
    // membership directly.
    match /GrowthInvites/{inviteId} {
      allow read, write: if false;
    }

    match /GrowthPartnerships/{partnershipId} {
      allow read: if signedIn()
                  && request.auth.uid in resource.data.memberUserIds;
      allow write: if false;
    }

    match /GrowthChallenges/{challengeId} {
      allow read: if signedIn()
                  && request.auth.uid in resource.data.memberUserIds;
      allow write: if false;
    }

    match /GrowthEncouragements/{encouragementId} {
      allow read: if signedIn()
                  && request.auth.uid in resource.data.memberUserIds;
      allow write: if false;
    }

    match /GrowthSocialBlocks/{blockId} {
      allow read, write: if false;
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

      // Local-first daily execution summary. Writes are idempotent by date key;
      // task definitions and their canonical completion fields remain in routineTasks.
      match /routineDays/{dateKey} {
        allow read: if signedIn() && request.auth.uid == uid;

        allow create: if signedIn()
                      && request.auth.uid == uid
                      && request.resource.data.userId == uid
                      && request.resource.data.ownerUid == uid
                      && request.resource.data.dateKey == dateKey
                      && request.resource.data.keys().hasOnly([
                        'dateKey', 'userId', 'ownerUid', 'mode', 'qualification',
                        'completedMeaningfulTaskCount', 'totalScheduledTaskCount',
                        'minimumTaskIds', 'skippedTaskIds', 'reminderDates',
                        'completions', 'schemaVersion', 'clientUpdatedAt', 'updatedAt'
                      ]);

        allow update: if signedIn()
                      && request.auth.uid == uid
                      && resource.data.userId == uid
                      && request.resource.data.userId == uid
                      && request.resource.data.ownerUid == uid
                      && request.resource.data.dateKey == dateKey
                      && request.resource.data.diff(resource.data).affectedKeys().hasOnly([
                        'mode', 'qualification', 'completedMeaningfulTaskCount',
                        'totalScheduledTaskCount', 'minimumTaskIds', 'skippedTaskIds',
                        'reminderDates', 'completions', 'schemaVersion',
                        'clientUpdatedAt', 'updatedAt'
                      ]);

        allow delete: if false;
      }

      // Compact rolling history for mature home views. It keeps aggregate
      // totals plus at most the recent daily buckets; raw task history remains
      // in routineDays/routineTasks.
      match /longTerm/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;

        allow create: if signedIn()
                      && request.auth.uid == uid
                      && doc == 'state'
                      && request.resource.data.userId == uid
                      && request.resource.data.ownerUid == uid
                      && request.resource.data.activeDays is int
                      && request.resource.data.activeDays >= 0
                      && request.resource.data.meaningfulActions is int
                      && request.resource.data.meaningfulActions >= 0
                      && request.resource.data.scheduledActions is int
                      && request.resource.data.scheduledActions >= 0
                      && request.resource.data.recentDays is list
                      && request.resource.data.recentDays.size() <= 370
                      && request.resource.data.keys().hasOnly([
                        'userId', 'ownerUid', 'activeDays', 'meaningfulActions', 'scheduledActions',
                        'qualifiedDays', 'longestStreak', 'firstActivityAt',
                        'lastActivityAt', 'achievedMilestoneIds', 'recentDays',
                        'schemaVersion', 'updatedAt'
                      ]);

        allow update: if signedIn()
                      && request.auth.uid == uid
                      && doc == 'state'
                      && resource.data.userId == uid
                      && request.resource.data.userId == uid
                      && request.resource.data.ownerUid == uid
                      && request.resource.data.activeDays is int
                      && request.resource.data.activeDays >= 0
                      && request.resource.data.meaningfulActions is int
                      && request.resource.data.meaningfulActions >= 0
                      && request.resource.data.scheduledActions is int
                      && request.resource.data.scheduledActions >= 0
                      && request.resource.data.recentDays is list
                      && request.resource.data.recentDays.size() <= 370
                      && request.resource.data.diff(resource.data).affectedKeys().hasOnly([
                        'activeDays', 'meaningfulActions', 'scheduledActions', 'qualifiedDays',
                        'longestStreak', 'firstActivityAt', 'lastActivityAt',
                        'achievedMilestoneIds', 'recentDays', 'schemaVersion',
                        'updatedAt'
                      ]);

        allow delete: if false;
      }

      // Day-by-day glow-up plan: one owner-only document holding the plan,
      // its occurrence records and the user's answers. The plan contains scan
      // observation labels, so only the owner may read it.
      match /glowPlan/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;

        allow create, update: if signedIn()
                              && request.auth.uid == uid
                              && doc == 'current'
                              && request.resource.data.userId == uid
                              && request.resource.data.ownerUid == uid
                              && request.resource.data.revision is int
                              && request.resource.data.revision >= 0
                              && (!exists(/databases/$(database)/documents/Routines/$(uid)/glowPlan/$(doc))
                                  || request.resource.data.revision >= resource.data.revision)
                              && request.resource.data.mode in ['basic', 'personalised']
                              && request.resource.data.planJson is string
                              && request.resource.data.planJson.size() < 900000
                              && request.resource.data.preferencesJson is string
                              && request.resource.data.preferencesJson.size() < 20000
                              && request.resource.data.keys().hasOnly([
                                'userId', 'ownerUid', 'revision', 'mode', 'schemaVersion',
                                'planJson', 'preferencesJson', 'clientUpdatedAt', 'updatedAt'
                              ]);

        allow delete: if signedIn() && request.auth.uid == uid;
      }

      // Generic (non-scan-personalised) skincare routine completion state,
      // keyed off the user's onboarding wake/bed schedule. One bounded
      // singleton document, mirroring the longTerm/state shape above.
      match /genericSkinCare/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;

        allow create: if signedIn()
                      && request.auth.uid == uid
                      && doc == 'state'
                      && request.resource.data.dateKey is string
                      && request.resource.data.completedStepIDs is list
                      && request.resource.data.completedStepIDs.size() <= 50
                      && request.resource.data.currentStreak is int
                      && request.resource.data.currentStreak >= 0
                      && request.resource.data.longestStreak is int
                      && request.resource.data.longestStreak >= 0
                      && request.resource.data.keys().hasOnly([
                        'dateKey', 'completedStepIDs', 'currentStreak',
                        'longestStreak', 'lastCompletedDateKey', 'updatedAt'
                      ]);

        allow update: if signedIn()
                      && request.auth.uid == uid
                      && doc == 'state'
                      && request.resource.data.dateKey is string
                      && request.resource.data.completedStepIDs is list
                      && request.resource.data.completedStepIDs.size() <= 50
                      && request.resource.data.currentStreak is int
                      && request.resource.data.currentStreak >= 0
                      && request.resource.data.longestStreak is int
                      && request.resource.data.longestStreak >= 0
                      && request.resource.data.diff(resource.data).affectedKeys().hasOnly([
                        'dateKey', 'completedStepIDs', 'currentStreak',
                        'longestStreak', 'lastCompletedDateKey', 'updatedAt'
                      ]);

        allow delete: if false;
      }

      // Resumable first-scan Ascension Plan. The canonical plan snapshot lives
      // here while executable actions are mirrored into routineTasks above.
      match /ascensionPlans/{doc} {
        allow read: if signedIn() && request.auth.uid == uid;

        allow create: if signedIn()
                      && request.auth.uid == uid
                      && request.resource.data.userId == uid
                      && request.resource.data.ownerUid == uid
                      && request.resource.data.keys().hasOnly([
                        'id', 'userId', 'ownerUid', 'sourceScanId', 'sourceScanType',
                        'baselineScore', 'strongestAreaTitle', 'selectedGoalId',
                        'recommendedGoalId', 'priorities', 'tasks', 'onboardingStage',
                        'firstActionCompleted', 'journeyDay', 'journeyDefinitionId',
                        'recordedAnalyticsEvents', 'snapshotJSON', 'schemaVersion',
                        'isActive', 'createdAt', 'updatedAt', 'completedAt'
                      ]);

        allow update: if signedIn()
                      && request.auth.uid == uid
                      && resource.data.userId == uid
                      && request.resource.data.userId == uid
                      && request.resource.data.ownerUid == uid
                      && request.resource.data.diff(resource.data).affectedKeys().hasOnly([
                        'sourceScanId', 'sourceScanType', 'baselineScore',
                        'strongestAreaTitle', 'selectedGoalId', 'recommendedGoalId',
                        'priorities', 'tasks', 'onboardingStage',
                        'firstActionCompleted', 'journeyDay', 'recordedAnalyticsEvents',
                        'snapshotJSON', 'isActive', 'updatedAt', 'completedAt'
                      ]);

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

    /* ========== Feature Board ========== */

    // All feature board reads and writes (submitting, voting, reporting,
    // moderation decisions) go through the authenticated backend API, which
    // uses the Admin SDK and bypasses these rules. Clients never touch these
    // collections directly.
    match /featureRequests/{requestId} {
      allow read, write: if false;
      match /votes/{voterId} { allow read, write: if false; }
      match /reports/{reporterId} { allow read, write: if false; }
    }
    match /featureRequestRateLimits/{uid} { allow read, write: if false; }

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
      // Voters load activePhotoURL, so it must be this owner's own Storage upload.
      let ownPhoto = !changed.hasAny(['activePhotoURL', 'activePhotoStoragePath', 'activePhotoId'])
                     || (
                       request.resource.data.activePhotoStoragePath
                         == 'ratings/' + uid + '/' + request.resource.data.activePhotoId + '.jpg'
                       && request.resource.data.activePhotoURL is string
                       && request.resource.data.activePhotoURL.matches(
                            '^https://firebasestorage[.]googleapis[.]com/v0/b/[^/]+/o/ratings%2F'
                            + uid + '%2F' + request.resource.data.activePhotoId + '[.]jpg([?].*)?$')
                     );
      return request.auth.uid == uid
             && request.resource.data.userId == uid
             && ownPhoto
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

    // Moderation fields are written only by the Admin SDK. While a profile is
    // held for review nobody (owner or voter) can make it votable again.
    function ratingsModerationRespected() {
      let held = 'moderationHold' in resource.data && resource.data.moderationHold == true;
      return !request.resource.data.diff(resource.data).affectedKeys().hasAny([
               'moderationHold', 'moderationStatus', 'moderationReason',
               'moderationUpdatedAt', 'reportCount'
             ])
             && (!held || request.resource.data.get('eligibleForRatings', false) != true);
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
                 // Elo updates trust winner/loser, so they must be the pick and the other side.
                 && (!('winnerUserId' in data) || data.winnerUserId == data.selectedUserId)
                 && (!('loserUserId' in data)
                     || (data.loserUserId in [data.leftUserId, data.rightUserId]
                         && data.loserUserId != data.selectedUserId))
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
      // A profile starts private: the cooldown probe or a first vote creates it,
      // and only the photo-activation update can make it votable.
      allow create: if signedIn()
                    && request.auth.uid == uid
                    && request.resource.data.userId == uid
                    && request.resource.data.keys().hasOnly([
                      'userId', 'cooldownCheckedAt', 'updatedAt', 'ratingsGivenCount',
                      'lastRatingGivenComparisonId', 'lastRatingGivenAt'
                    ])
                    && (!('ratingsGivenCount' in request.resource.data)
                        || (request.resource.data.ratingsGivenCount is int
                            && request.resource.data.ratingsGivenCount >= 0
                            && request.resource.data.ratingsGivenCount <= 1));
      allow update: if signedIn()
                    && ratingsModerationRespected()
                    && (validOwnerRatingsProfileUpdate(uid) || validCandidateEloUpdate(uid));
      allow delete: if false;

      // Users this voter never wants to see again. Read only by the owner.
      match /blockedUsers/{blockedUid} {
        allow read, delete: if signedIn() && request.auth.uid == uid;
        allow create: if signedIn()
                      && request.auth.uid == uid
                      && blockedUid != uid
                      && request.resource.data.keys().hasOnly(['blockedUserId', 'createdAt', 'reason'])
                      && request.resource.data.blockedUserId == blockedUid
                      && request.resource.data.createdAt == request.time
                      && (!('reason' in request.resource.data)
                          || request.resource.data.reason in ['blocked', 'reported']);
        allow update: if false;
      }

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

    // In-app reports of another user's Ratings photo. Reporters can create one
    // report per photo; only the Admin SDK (moderation) reads or changes them.
    match /ratingsPhotoReports/{reportId} {
      allow create: if signedIn()
                    && reportId == request.auth.uid + '_' + request.resource.data.reportedPhotoId
                    && request.resource.data.keys().hasOnly([
                      'reporterUserId', 'reportedUserId', 'reportedPhotoId', 'reason',
                      'details', 'status', 'createdAt'
                    ])
                    && request.resource.data.reporterUserId == request.auth.uid
                    && request.resource.data.reportedUserId is string
                    && request.resource.data.reportedUserId != request.auth.uid
                    && request.resource.data.reportedPhotoId is string
                    && request.resource.data.reportedPhotoId.size() > 0
                    && request.resource.data.reportedPhotoId.size() <= 64
                    && request.resource.data.reason in [
                      'nudity_or_sexual', 'minor', 'not_a_real_face', 'harassment_or_hate',
                      'violence', 'spam', 'impersonation', 'other'
                    ]
                    && (!('details' in request.resource.data)
                        || (request.resource.data.details is string
                            && request.resource.data.details.size() <= 500))
                    && request.resource.data.status == 'open'
                    && request.resource.data.createdAt == request.time;
      allow read, update, delete: if false;
    }

    function chatEmailIsCallers(field) {
      return !hasIncoming(field)
             || (hasAuthEmail()
                 && request.resource.data[field] is string
                 && request.resource.data[field].lower() == request.auth.token.email.lower());
    }

    match /CHATBOT_CHATS/{chatId} {
      allow read: if isOwnerExisting()
                  || (
                    signedIn()
                    && hasExisting('participantUids')
                    && request.auth.uid in resource.data.participantUids
                  )
                  || isLegacyEmailOwnerExisting()
                  // Legacy fallback list query `where email == <token email>`
                  // (AIscendChatRepository). Creates now force email to be the
                  // caller's own, so this cannot expose another user's chat.
                  || (
                    hasAuthEmail()
                    && request.auth.token.email_verified == true
                    && resource.data.email == request.auth.token.email
                  );

      // A client may only create its own chat. participantUids and a foreign
      // email would plant the doc in another user's chat list.
      allow create: if isOwnerIncoming()
                    && !hasIncoming('participantUids')
                    && (!hasIncoming('ownerUID') || request.resource.data.ownerUID == request.auth.uid)
                    && chatEmailIsCallers('email')
                    && chatEmailIsCallers('ownerEmail')
                    && chatEmailIsCallers('email_lower');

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

    /* ========== Account Deletion ========== */

    // Written by the app right before it deletes the Firebase user; the Admin
    // SDK worker deletes the account's data and records the outcome. A user can
    // re-submit (retry) but can never mark their own request as processed.
    function validAccountDeletionRequest(uid) {
      return request.resource.data.keys().hasOnly([
               'userId', 'email', 'status', 'source', 'requestedAt', 'appVersion'
             ])
             && request.resource.data.userId == uid
             && request.resource.data.status == 'pending'
             && request.resource.data.requestedAt == request.time
             // The deletion worker also deletes legacy email-keyed records, so
             // the email must be the caller's own.
             && (!('email' in request.resource.data)
                 || (request.resource.data.email is string
                     && request.resource.data.email.size() <= 320
                     && hasAuthEmail()
                     && request.resource.data.email.lower() == request.auth.token.email.lower()))
             && (!('source' in request.resource.data)
                 || request.resource.data.source in ['ios_profile', 'web'])
             && (!('appVersion' in request.resource.data)
                 || (request.resource.data.appVersion is string
                     && request.resource.data.appVersion.size() <= 40));
    }

    match /accountDeletionRequests/{uid} {
      allow get: if signedIn() && request.auth.uid == uid;
      allow create: if signedIn()
                    && request.auth.uid == uid
                    && validAccountDeletionRequest(uid);
      allow update: if signedIn()
                    && request.auth.uid == uid
                    && resource.data.userId == uid
                    && request.resource.data.diff(resource.data).affectedKeys().hasOnly([
                      'email', 'status', 'source', 'requestedAt', 'appVersion'
                    ])
                    && validAccountDeletionRequest(uid);
      allow list, delete: if false;
    }

    /* ========== Default Deny ========== */

    match /{document=**} {
      allow read, write: if false;
    }
  }
}
