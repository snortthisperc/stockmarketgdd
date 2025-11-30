-- ========================================
-- Group Permissions & Roles
-- ========================================

StockMarket.GroupPermissions = StockMarket.GroupPermissions or {}

function StockMarket.GroupPermissions:SetRole(groupId, ownerPly, targetSteamID, newRole)
    -- Only owner can change roles
    local ownerRole = StockMarket.Groups:GetPlayerRole(groupId, ownerPly)
    if ownerRole ~= StockMarket.Enums.GroupRole.OWNER then
        return false, "Only the owner can change roles"
    end
    
    sql.Query(string.format([[
        UPDATE stockmarket_group_members 
        SET role = %d 
        WHERE group_id = %d AND steam_id = %s
    ]], newRole, groupId, sql.SQLStr(targetSteamID)))
    
    return true, "Role updated"
end

function StockMarket.GroupPermissions:InviteMember(groupId, ownerPly, targetPly)
    local ownerRole = StockMarket.Groups:GetPlayerRole(groupId, ownerPly)
    if ownerRole < StockMarket.Enums.GroupRole.MANAGER then
        return false, "Insufficient permissions"
    end
    
    local group = StockMarket.Groups:GetGroup(groupId)
    if #group.members >= StockMarket.Config.Groups.maxMembers then
        return false, "Group is full"
    end
    
    -- Check if already member
    local existing = sql.Query(string.format([[
        SELECT * FROM stockmarket_group_members 
        WHERE group_id = %d AND steam_id = %s
    ]], groupId, sql.SQLStr(targetPly:SteamID64())))
    
    if existing then return false, "Already a member" end
    
    sql.Query(string.format([[
        INSERT INTO stockmarket_group_members (group_id, steam_id, role, daily_limit, joined)
        VALUES (%d, %s, %d, %f, %d)
    ]], groupId, sql.SQLStr(targetPly:SteamID64()), StockMarket.Enums.GroupRole.VIEWER, 
        StockMarket.Config.Groups.defaultTraderDailyLimit, os.time()))
    
    return true, "Member invited"
end
