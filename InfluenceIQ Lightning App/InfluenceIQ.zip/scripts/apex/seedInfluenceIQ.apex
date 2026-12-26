/**
 * InfluenceIQ Sample Data Seed Script (Idempotent)
 * ------------------------------------------------
 * Creates realistic sample data for demoing the Dashboard, Leaderboard,
 * Chart.js visualizations, and Top-5 Campaign Recommender.
 *
 * Safe to re-run: checks for existing records before inserting and
 * NEVER deletes existing Salesforce records.
 *
 * How to run (after deploying metadata and assigning InfluenceIQ_Admin):
 *   Salesforce CLI:
 *     sf apex run --file scripts/apex/seedInfluenceIQ.apex
 *   OR in VS Code:
 *     Open this file -> Select All -> Command Palette ->
 *     "SFDX: Execute Anonymous Apex with Currently Selected Text"
 */

// ---------------------------------------------------------------------------
// 1. Influencers (12 active creators across 6 niches)
//    Includes 6 Fitness creators so Fitness campaigns showcase Top 5 ranking.
// ---------------------------------------------------------------------------
List<Influencer__c> desiredInfluencers = new List<Influencer__c>{
    new Influencer__c(Name = 'Maya Rivera', Primary_Handle__c = '@mayafitpro', Niche__c = 'Fitness', Location__c = 'Austin, TX', Email__c = 'maya.rivera@example.com', Rate_Per_Post__c = 1800, Audience_Fit_Score__c = 94, Active__c = true),
    new Influencer__c(Name = 'Liam Carter', Primary_Handle__c = '@liamstrong', Niche__c = 'Fitness', Location__c = 'Denver, CO', Email__c = 'liam.carter@example.com', Rate_Per_Post__c = 1400, Audience_Fit_Score__c = 88, Active__c = true),
    new Influencer__c(Name = 'Zoe Brooks', Primary_Handle__c = '@zoewellness', Niche__c = 'Fitness', Location__c = 'Los Angeles, CA', Email__c = 'zoe.brooks@example.com', Rate_Per_Post__c = 1200, Audience_Fit_Score__c = 85, Active__c = true),
    new Influencer__c(Name = 'Noah Hayes', Primary_Handle__c = '@noahruns', Niche__c = 'Fitness', Location__c = 'Seattle, WA', Email__c = 'noah.hayes@example.com', Rate_Per_Post__c = 950, Audience_Fit_Score__c = 79, Active__c = true),
    new Influencer__c(Name = 'Chloe Kim', Primary_Handle__c = '@chloeyogaflow', Niche__c = 'Fitness', Location__c = 'Chicago, IL', Email__c = 'chloe.kim@example.com', Rate_Per_Post__c = 1600, Audience_Fit_Score__c = 91, Active__c = true),
    new Influencer__c(Name = 'Ethan Reed', Primary_Handle__c = '@ethanlifts', Niche__c = 'Fitness', Location__c = 'Miami, FL', Email__c = 'ethan.reed@example.com', Rate_Per_Post__c = 1100, Audience_Fit_Score__c = 72, Active__c = true),
    new Influencer__c(Name = 'Aarav Mehta', Primary_Handle__c = '@aaravtech', Niche__c = 'Tech', Location__c = 'San Jose, CA', Email__c = 'aarav.mehta@example.com', Rate_Per_Post__c = 2500, Audience_Fit_Score__c = 92, Active__c = true),
    new Influencer__c(Name = 'Priya Nair', Primary_Handle__c = '@priyadev', Niche__c = 'Tech', Location__c = 'Bengaluru, IN', Email__c = 'priya.nair@example.com', Rate_Per_Post__c = 1500, Audience_Fit_Score__c = 89, Active__c = true),
    new Influencer__c(Name = 'Sofia Laurent', Primary_Handle__c = '@sofiaedits', Niche__c = 'Fashion', Location__c = 'New York, NY', Email__c = 'sofia.laurent@example.com', Rate_Per_Post__c = 3000, Audience_Fit_Score__c = 87, Active__c = true),
    new Influencer__c(Name = 'Marco Rossi', Primary_Handle__c = '@marcocooks', Niche__c = 'Food', Location__c = 'Boston, MA', Email__c = 'marco.rossi@example.com', Rate_Per_Post__c = 1300, Audience_Fit_Score__c = 84, Active__c = true),
    new Influencer__c(Name = 'Hana Sato', Primary_Handle__c = '@hanaglows', Niche__c = 'Beauty', Location__c = 'Toronto, CA', Email__c = 'hana.sato@example.com', Rate_Per_Post__c = 1900, Audience_Fit_Score__c = 90, Active__c = true),
    new Influencer__c(Name = 'Lucas Silva', Primary_Handle__c = '@lucasroams', Niche__c = 'Travel', Location__c = 'San Diego, CA', Email__c = 'lucas.silva@example.com', Rate_Per_Post__c = 2100, Audience_Fit_Score__c = 76, Active__c = true)
};

Map<String, Influencer__c> influencersByHandle = new Map<String, Influencer__c>();
for (Influencer__c existing : [SELECT Id, Name, Primary_Handle__c FROM Influencer__c]) {
    influencersByHandle.put(existing.Primary_Handle__c.toLowerCase(), existing);
}

List<Influencer__c> newInfluencers = new List<Influencer__c>();
for (Influencer__c inf : desiredInfluencers) {
    if (!influencersByHandle.containsKey(inf.Primary_Handle__c.toLowerCase())) {
        newInfluencers.add(inf);
    }
}
if (!newInfluencers.isEmpty()) {
    insert newInfluencers;
    for (Influencer__c inf : newInfluencers) {
        influencersByHandle.put(inf.Primary_Handle__c.toLowerCase(), inf);
    }
}

// ---------------------------------------------------------------------------
// 2. Social Profiles (24 accounts across Instagram, YouTube, TikTok, X, LinkedIn)
// ---------------------------------------------------------------------------
Set<String> existingProfileKeys = new Set<String>();
for (Social_Profile__c sp : [SELECT Influencer__c, Platform__c, Handle__c FROM Social_Profile__c]) {
    existingProfileKeys.add(sp.Influencer__c + '|' + sp.Platform__c + '|' + sp.Handle__c.toLowerCase());
}

List<Social_Profile__c> desiredProfiles = new List<Social_Profile__c>{
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@mayafitpro').Id, Platform__c = 'Instagram', Handle__c = '@mayafitpro', Profile_URL__c = 'https://instagram.com/mayafitpro', Followers__c = 185000, Avg_Likes__c = 14800, Avg_Comments__c = 620, Avg_Shares__c = 980, Avg_Views__c = 92000, Engagement_Rate__c = 8.9, Audience_Fit_Score__c = 95, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@mayafitpro').Id, Platform__c = 'TikTok', Handle__c = '@mayafitpro', Profile_URL__c = 'https://tiktok.com/@mayafitpro', Followers__c = 240000, Avg_Likes__c = 22000, Avg_Comments__c = 940, Avg_Shares__c = 1800, Avg_Views__c = 310000, Engagement_Rate__c = 9.4, Audience_Fit_Score__c = 93, Verified__c = true, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@liamstrong').Id, Platform__c = 'Instagram', Handle__c = '@liamstrong', Profile_URL__c = 'https://instagram.com/liamstrong', Followers__c = 112000, Avg_Likes__c = 7600, Avg_Comments__c = 320, Avg_Shares__c = 410, Avg_Views__c = 54000, Engagement_Rate__c = 7.4, Audience_Fit_Score__c = 89, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@liamstrong').Id, Platform__c = 'YouTube', Handle__c = 'LiamStrongFit', Profile_URL__c = 'https://youtube.com/@LiamStrongFit', Followers__c = 98000, Avg_Likes__c = 5400, Avg_Comments__c = 480, Avg_Shares__c = 290, Avg_Views__c = 68000, Engagement_Rate__c = 6.9, Audience_Fit_Score__c = 87, Verified__c = false, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@zoewellness').Id, Platform__c = 'TikTok', Handle__c = '@zoewellness', Profile_URL__c = 'https://tiktok.com/@zoewellness', Followers__c = 96000, Avg_Likes__c = 7100, Avg_Comments__c = 280, Avg_Shares__c = 520, Avg_Views__c = 89000, Engagement_Rate__c = 8.1, Audience_Fit_Score__c = 86, Verified__c = false, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@zoewellness').Id, Platform__c = 'Instagram', Handle__c = '@zoewellness', Profile_URL__c = 'https://instagram.com/zoewellness', Followers__c = 64000, Avg_Likes__c = 4200, Avg_Comments__c = 190, Avg_Shares__c = 210, Avg_Views__c = 32000, Engagement_Rate__c = 7.1, Audience_Fit_Score__c = 84, Verified__c = false, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@noahruns').Id, Platform__c = 'X', Handle__c = '@noahruns', Profile_URL__c = 'https://x.com/noahruns', Followers__c = 41000, Avg_Likes__c = 1900, Avg_Comments__c = 140, Avg_Shares__c = 320, Avg_Views__c = 29000, Engagement_Rate__c = 5.6, Audience_Fit_Score__c = 80, Verified__c = false, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@noahruns').Id, Platform__c = 'Instagram', Handle__c = '@noahruns', Profile_URL__c = 'https://instagram.com/noahruns', Followers__c = 38000, Avg_Likes__c = 2100, Avg_Comments__c = 95, Avg_Shares__c = 120, Avg_Views__c = 18000, Engagement_Rate__c = 6.1, Audience_Fit_Score__c = 78, Verified__c = false, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@chloeyogaflow').Id, Platform__c = 'YouTube', Handle__c = 'ChloeYogaFlow', Profile_URL__c = 'https://youtube.com/@ChloeYogaFlow', Followers__c = 152000, Avg_Likes__c = 9800, Avg_Comments__c = 710, Avg_Shares__c = 620, Avg_Views__c = 110000, Engagement_Rate__c = 7.8, Audience_Fit_Score__c = 92, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@chloeyogaflow').Id, Platform__c = 'Instagram', Handle__c = '@chloeyogaflow', Profile_URL__c = 'https://instagram.com/chloeyogaflow', Followers__c = 128000, Avg_Likes__c = 8600, Avg_Comments__c = 440, Avg_Shares__c = 510, Avg_Views__c = 64000, Engagement_Rate__c = 7.3, Audience_Fit_Score__c = 90, Verified__c = true, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@ethanlifts').Id, Platform__c = 'Instagram', Handle__c = '@ethanlifts', Profile_URL__c = 'https://instagram.com/ethanlifts', Followers__c = 52000, Avg_Likes__c = 2200, Avg_Comments__c = 110, Avg_Shares__c = 85, Avg_Views__c = 21000, Engagement_Rate__c = 4.6, Audience_Fit_Score__c = 73, Verified__c = false, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@ethanlifts').Id, Platform__c = 'TikTok', Handle__c = '@ethanlifts', Profile_URL__c = 'https://tiktok.com/@ethanlifts', Followers__c = 44000, Avg_Likes__c = 2100, Avg_Comments__c = 88, Avg_Shares__c = 120, Avg_Views__c = 26000, Engagement_Rate__c = 4.9, Audience_Fit_Score__c = 71, Verified__c = false, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@aaravtech').Id, Platform__c = 'YouTube', Handle__c = 'AaravTechReviews', Profile_URL__c = 'https://youtube.com/@AaravTechReviews', Followers__c = 320000, Avg_Likes__c = 19500, Avg_Comments__c = 1600, Avg_Shares__c = 1250, Avg_Views__c = 285000, Engagement_Rate__c = 7.9, Audience_Fit_Score__c = 93, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@aaravtech').Id, Platform__c = 'LinkedIn', Handle__c = 'aarav-mehta-tech', Profile_URL__c = 'https://linkedin.com/in/aarav-mehta-tech', Followers__c = 68000, Avg_Likes__c = 2600, Avg_Comments__c = 280, Avg_Shares__c = 490, Avg_Views__c = 46000, Engagement_Rate__c = 5.1, Audience_Fit_Score__c = 91, Verified__c = true, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@priyadev').Id, Platform__c = 'LinkedIn', Handle__c = 'priya-nair-dev', Profile_URL__c = 'https://linkedin.com/in/priya-nair-dev', Followers__c = 84000, Avg_Likes__c = 4100, Avg_Comments__c = 390, Avg_Shares__c = 640, Avg_Views__c = 58000, Engagement_Rate__c = 6.3, Audience_Fit_Score__c = 90, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@priyadev').Id, Platform__c = 'X', Handle__c = '@priyadev', Profile_URL__c = 'https://x.com/priyadev', Followers__c = 59000, Avg_Likes__c = 2900, Avg_Comments__c = 240, Avg_Shares__c = 510, Avg_Views__c = 42000, Engagement_Rate__c = 6.0, Audience_Fit_Score__c = 88, Verified__c = true, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@sofiaedits').Id, Platform__c = 'Instagram', Handle__c = '@sofiaedits', Profile_URL__c = 'https://instagram.com/sofiaedits', Followers__c = 290000, Avg_Likes__c = 18900, Avg_Comments__c = 890, Avg_Shares__c = 1100, Avg_Views__c = 145000, Engagement_Rate__c = 7.2, Audience_Fit_Score__c = 88, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@sofiaedits').Id, Platform__c = 'TikTok', Handle__c = '@sofiaedits', Profile_URL__c = 'https://tiktok.com/@sofiaedits', Followers__c = 215000, Avg_Likes__c = 16200, Avg_Comments__c = 640, Avg_Shares__c = 1320, Avg_Views__c = 210000, Engagement_Rate__c = 8.0, Audience_Fit_Score__c = 86, Verified__c = true, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@marcocooks').Id, Platform__c = 'YouTube', Handle__c = 'MarcoCooks', Profile_URL__c = 'https://youtube.com/@MarcoCooks', Followers__c = 142000, Avg_Likes__c = 8100, Avg_Comments__c = 560, Avg_Shares__c = 710, Avg_Views__c = 118000, Engagement_Rate__c = 6.6, Audience_Fit_Score__c = 85, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@marcocooks').Id, Platform__c = 'Instagram', Handle__c = '@marcocooks', Profile_URL__c = 'https://instagram.com/marcocooks', Followers__c = 78000, Avg_Likes__c = 4500, Avg_Comments__c = 260, Avg_Shares__c = 380, Avg_Views__c = 49000, Engagement_Rate__c = 6.4, Audience_Fit_Score__c = 83, Verified__c = false, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@hanaglows').Id, Platform__c = 'Instagram', Handle__c = '@hanaglows', Profile_URL__c = 'https://instagram.com/hanaglows', Followers__c = 164000, Avg_Likes__c = 12900, Avg_Comments__c = 730, Avg_Shares__c = 840, Avg_Views__c = 98000, Engagement_Rate__c = 8.4, Audience_Fit_Score__c = 91, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@hanaglows').Id, Platform__c = 'TikTok', Handle__c = '@hanaglows', Profile_URL__c = 'https://tiktok.com/@hanaglows', Followers__c = 198000, Avg_Likes__c = 17500, Avg_Comments__c = 810, Avg_Shares__c = 1450, Avg_Views__c = 265000, Engagement_Rate__c = 9.0, Audience_Fit_Score__c = 89, Verified__c = true, Active__c = true),

    new Social_Profile__c(Influencer__c = influencersByHandle.get('@lucasroams').Id, Platform__c = 'YouTube', Handle__c = 'LucasRoams', Profile_URL__c = 'https://youtube.com/@LucasRoams', Followers__c = 118000, Avg_Likes__c = 4200, Avg_Comments__c = 290, Avg_Shares__c = 210, Avg_Views__c = 64000, Engagement_Rate__c = 4.1, Audience_Fit_Score__c = 77, Verified__c = true, Active__c = true),
    new Social_Profile__c(Influencer__c = influencersByHandle.get('@lucasroams').Id, Platform__c = 'X', Handle__c = '@lucasroams', Profile_URL__c = 'https://x.com/lucasroams', Followers__c = 34000, Avg_Likes__c = 980, Avg_Comments__c = 64, Avg_Shares__c = 115, Avg_Views__c = 15000, Engagement_Rate__c = 3.5, Audience_Fit_Score__c = 75, Verified__c = false, Active__c = true)
};

List<Social_Profile__c> newProfiles = new List<Social_Profile__c>();
for (Social_Profile__c sp : desiredProfiles) {
    String key = sp.Influencer__c + '|' + sp.Platform__c + '|' + sp.Handle__c.toLowerCase();
    if (!existingProfileKeys.contains(key)) {
        newProfiles.add(sp);
    }
}
if (!newProfiles.isEmpty()) {
    insert newProfiles;
}

// ---------------------------------------------------------------------------
// 3. Metric Snapshots (3 dates per influencer: -60d, -30d, today = 36 rows)
// ---------------------------------------------------------------------------
Map<Id, Decimal> latestFollowersByInf = new Map<Id, Decimal>();
for (Social_Profile__c sp : [
    SELECT Influencer__c, Followers__c
    FROM Social_Profile__c
    WHERE Active__c = true
]) {
    Decimal current = latestFollowersByInf.containsKey(sp.Influencer__c) ? latestFollowersByInf.get(sp.Influencer__c) : 0;
    latestFollowersByInf.put(sp.Influencer__c, current + (sp.Followers__c != null ? sp.Followers__c : 0));
}

Set<String> existingSnapKeys = new Set<String>();
for (Metric_Snapshot__c ms : [
    SELECT Influencer__c, Snapshot_Date__c
    FROM Metric_Snapshot__c
    WHERE Social_Profile__c = null
]) {
    existingSnapKeys.add(ms.Influencer__c + '|' + String.valueOf(ms.Snapshot_Date__c));
}

Date d60 = Date.today().addDays(-60);
Date d30 = Date.today().addDays(-30);
Date d0 = Date.today();

Map<String, Decimal> growthFactorByHandle = new Map<String, Decimal>{
    '@mayafitpro' => 0.78, '@liamstrong' => 0.84, '@zoewellness' => 0.81,
    '@noahruns' => 0.89, '@chloeyogaflow' => 0.80, '@ethanlifts' => 0.94,
    '@aaravtech' => 0.82, '@priyadev' => 0.83, '@sofiaedits' => 0.86,
    '@marcocooks' => 0.87, '@hanaglows' => 0.79, '@lucasroams' => 0.93
};

Map<String, Decimal> baseScoreByHandle = new Map<String, Decimal>{
    '@mayafitpro' => 84, '@liamstrong' => 74, '@zoewellness' => 71,
    '@noahruns' => 60, '@chloeyogaflow' => 78, '@ethanlifts' => 44,
    '@aaravtech' => 81, '@priyadev' => 73, '@sofiaedits' => 72,
    '@marcocooks' => 65, '@hanaglows' => 82, '@lucasroams' => 46
};

List<Metric_Snapshot__c> newSnapshots = new List<Metric_Snapshot__c>();
for (String handle : growthFactorByHandle.keySet()) {
    Influencer__c inf = influencersByHandle.get(handle);
    if (inf == null) {
        continue;
    }
    Decimal totalNow = latestFollowersByInf.containsKey(inf.Id) ? latestFollowersByInf.get(inf.Id) : 50000;
    Decimal startFactor = growthFactorByHandle.get(handle);
    Decimal midFactor = (startFactor + 1.0) / 2.0;
    Decimal baseScore = baseScoreByHandle.get(handle);

    List<Date> dates = new List<Date>{ d60, d30, d0 };
    List<Decimal> factors = new List<Decimal>{ startFactor, midFactor, 1.0 };
    List<Decimal> scores = new List<Decimal>{ baseScore, baseScore + 4, baseScore + 8 };

    for (Integer i = 0; i < dates.size(); i++) {
        String key = inf.Id + '|' + String.valueOf(dates[i]);
        if (!existingSnapKeys.contains(key)) {
            Decimal fol = (totalNow * factors[i]).setScale(0, RoundingMode.HALF_UP);
            newSnapshots.add(
                new Metric_Snapshot__c(
                    Influencer__c = inf.Id,
                    Snapshot_Date__c = dates[i],
                    Follower_Count__c = fol,
                    Engagement_Rate__c = (6.0 + i * 0.4).setScale(2),
                    InfluenceIQ_Score__c = (scores[i] > 98.0) ? 98.0 : scores[i],
                    Estimated_Reach__c = fol
                )
            );
        }
    }
}
if (!newSnapshots.isEmpty()) {
    insert newSnapshots;
}

// ---------------------------------------------------------------------------
// 4. Brand Campaigns (4 campaigns across varied niches, budgets, statuses)
// ---------------------------------------------------------------------------
List<Brand_Campaign__c> desiredCampaigns = new List<Brand_Campaign__c>{
    new Brand_Campaign__c(Name = 'PulseWear Summer Fitness Launch', Brand_Name__c = 'PulseWear', Target_Niche__c = 'Fitness', Budget__c = 15000, Max_Cost_Per_Influencer__c = 2000, Target_Min_Score__c = 50, Start_Date__c = Date.today().addDays(-10), End_Date__c = Date.today().addDays(50), Status__c = 'Active', Objective__c = 'Drive awareness and conversions for the summer activewear collection.'),
    new Brand_Campaign__c(Name = 'NovaTech AI Device Showcase', Brand_Name__c = 'NovaTech', Target_Niche__c = 'Tech', Budget__c = 20000, Max_Cost_Per_Influencer__c = 3000, Target_Min_Score__c = 60, Start_Date__c = Date.today().addDays(7), End_Date__c = Date.today().addDays(60), Status__c = 'Planned', Objective__c = 'Generate in-depth product reviews and developer tutorials.'),
    new Brand_Campaign__c(Name = 'GlowLab Spring Skincare Recap', Brand_Name__c = 'GlowLab', Target_Niche__c = 'Beauty', Budget__c = 12000, Max_Cost_Per_Influencer__c = 2500, Start_Date__c = Date.today().addDays(-75), End_Date__c = Date.today().addDays(-15), Status__c = 'Completed', Objective__c = 'Promote serum launch with before/after video reels.'),
    new Brand_Campaign__c(Name = 'FitFuel Q1 Performance Sprint', Brand_Name__c = 'FitFuel', Target_Niche__c = 'Fitness', Budget__c = 18000, Max_Cost_Per_Influencer__c = 2500, Start_Date__c = Date.today().addDays(-90), End_Date__c = Date.today().addDays(-20), Status__c = 'Completed', Objective__c = 'Boost direct-to-consumer hydration pack subscriptions.')
};

Map<String, Brand_Campaign__c> campaignsByName = new Map<String, Brand_Campaign__c>();
for (Brand_Campaign__c existing : [SELECT Id, Name FROM Brand_Campaign__c]) {
    campaignsByName.put(existing.Name.toLowerCase(), existing);
}

List<Brand_Campaign__c> newCampaigns = new List<Brand_Campaign__c>();
for (Brand_Campaign__c camp : desiredCampaigns) {
    if (!campaignsByName.containsKey(camp.Name.toLowerCase())) {
        newCampaigns.add(camp);
    }
}
if (!newCampaigns.isEmpty()) {
    insert newCampaigns;
    for (Brand_Campaign__c camp : newCampaigns) {
        campaignsByName.put(camp.Name.toLowerCase(), camp);
    }
}

// ---------------------------------------------------------------------------
// 5. Collaborations (10 links across Completed, Confirmed, Negotiating, Invited)
//    Note: PulseWear leaves multiple Fitness creators unlinked for Top-5 demo!
// ---------------------------------------------------------------------------
Set<String> existingCollabKeys = new Set<String>();
for (Collaboration__c col : [SELECT Brand_Campaign__c, Influencer__c FROM Collaboration__c]) {
    existingCollabKeys.add(col.Brand_Campaign__c + '|' + col.Influencer__c);
}

Id cPulse = campaignsByName.get('pulsewear summer fitness launch').Id;
Id cNova = campaignsByName.get('novatech ai device showcase').Id;
Id cGlow = campaignsByName.get('glowlab spring skincare recap').Id;
Id cFuel = campaignsByName.get('fitfuel q1 performance sprint').Id;

List<Collaboration__c> desiredCollabs = new List<Collaboration__c>{
    new Collaboration__c(Brand_Campaign__c = cFuel, Influencer__c = influencersByHandle.get('@mayafitpro').Id, Status__c = 'Completed', Agreed_Fee__c = 1800, Actual_Reach__c = 215000, Actual_Engagement__c = 19200, Revenue_Generated__c = 7200, Deliverables__c = '2 Reels, 3 Stories', Collaboration_Date__c = Date.today().addDays(-45)),
    new Collaboration__c(Brand_Campaign__c = cFuel, Influencer__c = influencersByHandle.get('@liamstrong').Id, Status__c = 'Completed', Agreed_Fee__c = 1400, Actual_Reach__c = 132000, Actual_Engagement__c = 9800, Revenue_Generated__c = 4600, Deliverables__c = '1 YouTube Integration, 1 Reel', Collaboration_Date__c = Date.today().addDays(-42)),
    new Collaboration__c(Brand_Campaign__c = cFuel, Influencer__c = influencersByHandle.get('@chloeyogaflow').Id, Status__c = 'Completed', Agreed_Fee__c = 1600, Actual_Reach__c = 168000, Actual_Engagement__c = 12400, Revenue_Generated__c = 5800, Deliverables__c = '1 Tutorial Video, 2 Posts', Collaboration_Date__c = Date.today().addDays(-38)),
    new Collaboration__c(Brand_Campaign__c = cFuel, Influencer__c = influencersByHandle.get('@ethanlifts').Id, Status__c = 'Completed', Agreed_Fee__c = 1100, Actual_Reach__c = 44000, Actual_Engagement__c = 2100, Revenue_Generated__c = 1750, Deliverables__c = '2 Static Posts', Collaboration_Date__c = Date.today().addDays(-35)),

    new Collaboration__c(Brand_Campaign__c = cGlow, Influencer__c = influencersByHandle.get('@hanaglows').Id, Status__c = 'Completed', Agreed_Fee__c = 1900, Actual_Reach__c = 240000, Actual_Engagement__c = 21100, Revenue_Generated__c = 7900, Deliverables__c = '2 TikToks, 1 Reel', Collaboration_Date__c = Date.today().addDays(-30)),
    new Collaboration__c(Brand_Campaign__c = cGlow, Influencer__c = influencersByHandle.get('@sofiaedits').Id, Status__c = 'Completed', Agreed_Fee__c = 3000, Actual_Reach__c = 195000, Actual_Engagement__c = 14200, Revenue_Generated__c = 8400, Deliverables__c = '1 Carousel, 1 Reel', Collaboration_Date__c = Date.today().addDays(-28)),

    new Collaboration__c(Brand_Campaign__c = cNova, Influencer__c = influencersByHandle.get('@aaravtech').Id, Status__c = 'Completed', Agreed_Fee__c = 2500, Actual_Reach__c = 278000, Actual_Engagement__c = 22400, Revenue_Generated__c = 9800, Deliverables__c = '1 Full Review Video', Collaboration_Date__c = Date.today().addDays(-12)),
    new Collaboration__c(Brand_Campaign__c = cNova, Influencer__c = influencersByHandle.get('@priyadev').Id, Status__c = 'Negotiating', Agreed_Fee__c = 1500, Deliverables__c = '1 LinkedIn Series, 2 X Threads', Collaboration_Date__c = Date.today().addDays(14)),

    new Collaboration__c(Brand_Campaign__c = cPulse, Influencer__c = influencersByHandle.get('@zoewellness').Id, Status__c = 'Confirmed', Agreed_Fee__c = 1200, Actual_Reach__c = 76000, Actual_Engagement__c = 5900, Deliverables__c = '2 TikTok Videos', Collaboration_Date__c = Date.today().addDays(10)),
    new Collaboration__c(Brand_Campaign__c = cPulse, Influencer__c = influencersByHandle.get('@noahruns').Id, Status__c = 'Invited', Agreed_Fee__c = 950, Deliverables__c = '1 X Thread, 1 Instagram Post', Collaboration_Date__c = Date.today().addDays(18))
};

List<Collaboration__c> newCollabs = new List<Collaboration__c>();
for (Collaboration__c col : desiredCollabs) {
    String key = col.Brand_Campaign__c + '|' + col.Influencer__c;
    if (!existingCollabKeys.contains(key)) {
        newCollabs.add(col);
    }
}
if (!newCollabs.isEmpty()) {
    insert newCollabs;
}

// ---------------------------------------------------------------------------
// 6. Score all seeded influencers immediately using InfluencerScoringService
// ---------------------------------------------------------------------------
Set<Id> seededIds = new Set<Id>();
for (Influencer__c inf : desiredInfluencers) {
    Influencer__c saved = influencersByHandle.get(inf.Primary_Handle__c.toLowerCase());
    if (saved != null) {
        seededIds.add(saved.Id);
    }
}

InfluencerScoringService.ScoringResult scoreRes = InfluencerScoringService.scoreInfluencers(seededIds, false);

System.debug('InfluenceIQ Seed Complete:');
System.debug('  New Influencers: ' + newInfluencers.size());
System.debug('  New Social Profiles: ' + newProfiles.size());
System.debug('  New Metric Snapshots: ' + newSnapshots.size());
System.debug('  New Brand Campaigns: ' + newCampaigns.size());
System.debug('  New Collaborations: ' + newCollabs.size());
System.debug('  Scored Updated: ' + scoreRes.updatedCount + ' / ' + scoreRes.processedCount + ' (Errors: ' + scoreRes.errors.size() + ')');
