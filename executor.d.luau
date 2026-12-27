-- Types for the executor globals this library uses. Pass to luau-lsp with --definitions.
declare function gethui(): Instance
declare function setclipboard(text: string): ()
declare function getgenv(): { [string]: any }
declare function readfile(path: string): string
declare function writefile(path: string, content: string): ()
declare function isfile(path: string): boolean
declare function isfolder(path: string): boolean
declare function makefolder(path: string): ()
declare function delfile(path: string): ()
declare function listfiles(path: string): { string }
declare function getcustomasset(path: string): string
declare getobjects: ((asset: string) -> { Instance })?
declare function queue_on_teleport(code: string): ()
declare function queueonteleport(code: string): ()
declare getclipboard: (() -> string)?
