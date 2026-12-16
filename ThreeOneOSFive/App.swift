private func isExpired(_ expiresString: String?) -> Bool {
    guard let raw = expiresString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
        return false // Permanente (sin fecha = nunca expira)
    }
    
    // Intenta formato ISO 8601 completo (para minutos)
    let isoFormatter = ISO8601DateFormatter()
    if let expDate = isoFormatter.date(from: raw) {
        return Date() >= expDate
    }
    
    // Intenta formato yyyy-MM-dd (para días)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "yyyy-MM-dd"
    if let expDate = formatter.date(from: raw),
       let endOfDay = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: expDate) {
        return Date() >= endOfDay
    }
    
    return false
}