#import <Foundation/Foundation.h>

static inline BOOL XyoFPSProfile(void) {
    // Do not change the user's resolution choice or apply this to older games.
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    return ![prefs objectForKey:@"javaFastFrames"] || [prefs boolForKey:@"javaFastFrames"];
}

static inline BOOL XyoTuneOptions(NSString *directory,BOOL enabled,NSError **error){
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *file=[directory stringByAppendingPathComponent:@"options.txt"];
    NSString *backup=[directory stringByAppendingPathComponent:@".xyo-fps-options.json"];
    BOOL saved=[fm fileExistsAtPath:backup],exists=[fm fileExistsAtPath:file];
    if(!enabled && !saved)return YES;
    for(NSString *path in @[file,backup]){
        NSDictionary *attributes=[fm attributesOfItemAtPath:path error:nil];
        if(attributes && (![attributes.fileType isEqual:NSFileTypeRegular] || attributes.fileSize>4000000))return NO;
    }
    NSString *old=exists?[NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:error]:@"";
    if(!old)return NO;
    NSDictionary *tuning=@{@"version":@"3955",@"menuBackgroundBlurriness":@"0",
        @"maxFps":@"60",@"enableVsync":@"false",@"renderClouds":@"\"false\"",
        @"graphicsMode":@"0",@"renderDistance":@"2",@"simulationDistance":@"5",
        @"biomeBlendRadius":@"0",@"mipmapLevels":@"0",@"particles":@"2",
        @"entityShadows":@"false",@"entityDistanceScaling":@"0.6",@"ao":@"false"};
    NSMutableDictionary *previous=[NSMutableDictionary dictionary];
    if(saved){
        NSData *record=[NSData dataWithContentsOfFile:backup options:0 error:error];
        NSDictionary *snapshot=record?[NSJSONSerialization JSONObjectWithData:record options:0 error:error]:nil;
        if(![snapshot isKindOfClass:NSDictionary.class])return NO;
        for(NSString *key in tuning){
            id original=snapshot[key];
            if(!original || (original!=NSNull.null && (![original isKindOfClass:NSString.class] ||
               [original rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location!=NSNotFound)))return NO;
            previous[key]=original;
        }
    }
    NSMutableArray *lines=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    NSArray *input=[old componentsSeparatedByString:@"\n"];
    for(NSUInteger i=0;i<input.count;i++){
        NSString *line=input[i];if(i==input.count-1 && !line.length)break;
        NSRange separator=[line rangeOfString:@":"];
        if(separator.location==NSNotFound){[lines addObject:line];continue;}
        NSString *key=[line substringToIndex:separator.location];
        NSString *value=[line substringFromIndex:separator.location+1];
        if(!tuning[key]){[lines addObject:line];continue;}
        [seen addObject:key];
        if(!saved)previous[key]=value;
        // Preserve changes made in Minecraft after the profile was activated.
        if([key isEqual:@"version"] || (saved && ![value isEqual:tuning[key]])){
            [lines addObject:line];continue;
        }
        id next=enabled?tuning[key]:previous[key];
        if(next!=NSNull.null)[lines addObject:[NSString stringWithFormat:@"%@:%@",key,next]];
    }
    if(enabled){
        for(NSString *key in [tuning.allKeys sortedArrayUsingSelector:@selector(compare:)]){
            if([seen containsObject:key])continue;
            if(!saved)previous[key]=NSNull.null;
            [lines addObject:[NSString stringWithFormat:@"%@:%@",key,tuning[key]]];
        }
        if(!saved){
            NSData *record=[NSJSONSerialization dataWithJSONObject:previous options:NSJSONWritingSortedKeys error:error];
            if(!record || ![record writeToFile:backup options:NSDataWritingAtomic error:error])return NO;
        }
    }
    NSString *updated=[[lines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
    if(![updated isEqual:old] && ![updated writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:error])return NO;
    return enabled || [fm removeItemAtPath:backup error:error];
}
