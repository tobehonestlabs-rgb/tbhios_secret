import Foundation

public enum SupabaseKeys {
    public static let supabaseURL = URL(string: "https://xtbnfcxukzvvdhgkcuhz.supabase.co")!
    public static let supabaseURLString = "https://xtbnfcxukzvvdhgkcuhz.supabase.co"
    
    /// TBH web API. Admin-only actions (delete account, open a conversation,
    /// mark a message read) go through these routes with the user's session token.
    public static let apiBaseURL = URL(string: "https://www.tbht.link")!
    
    public static let profilePictureBucket = "avatars"
    public static let photosBucket = "images"
    
    public static let anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh0Ym5mY3h1a3p2dmRoZ2tjdWh6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjAwNDM1OTMsImV4cCI6MjA3NTYxOTU5M30.GKLBOA3rRtL_iEirV7yGOYKzv0OsI88gn7W85o1LhHE"
    
    public static let userTable = "users_table"
    /// Columns of other people's profiles the app may read (never email, IP or birthdate).
    public static let publicProfileColumns = "user_id,username,pfp,slug,is_profile_complete"
    /// Columns of the signed-in user's own profile the app reads.
    public static let ownProfileColumns = "user_id,username,pfp,slug,active_subscription,is_sharing,created_at,is_profile_complete"
    public static let usersDataTable = "users_data"
    public static let linksTable = "share_links"
    public static let messageTable = "messages"
    public static let conversationsTable = "conversations"
    public static let conversationMessagesTable = "conversation_messages"
    public static let fcmTokensTable = "fcm_tokens"
}
