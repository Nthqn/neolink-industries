-- Met chaque evenement Windows sur une seule ligne avant envoi syslog
function aplatir(tag, ts, record)
    local m = record["Message"]
    if m then
        m = m:gsub("^\239\187\191", "")      -- BOM UTF-8 eventuel
        m = m:gsub("[\r\n\t]+", " ")
        m = m:gsub("%s%s+", " ")
        record["Message"] = m
    end
    return 2, ts, record
end
