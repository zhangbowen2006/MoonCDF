import http from 'node:http';
import {readFile,stat} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../generated/web/',import.meta.url));
const mime={'.html':'text/html; charset=utf-8','.css':'text/css; charset=utf-8','.mjs':'text/javascript; charset=utf-8','.js':'text/javascript; charset=utf-8','.wasm':'application/wasm','.json':'application/json'};
const server=http.createServer(async(req,res)=>{
  try {
    if(req.method!=='GET' && req.method!=='HEAD') {res.writeHead(405);res.end();return;}
    const pathname=decodeURIComponent(new URL(req.url,'http://localhost').pathname);
    const filename=path.resolve(root,'.'+(pathname==='/'?'/index.html':pathname));
    const relative=path.relative(root,filename);
    if(relative.startsWith('..') || path.isAbsolute(relative)) {res.writeHead(403);res.end();return;}
    if(!(await stat(filename)).isFile()) {res.writeHead(404);res.end();return;}
    const content=await readFile(filename);
    res.writeHead(200,{'content-type':mime[path.extname(filename)]??'application/octet-stream','cache-control':'no-store','x-content-type-options':'nosniff',
      'content-security-policy':"default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; worker-src 'self'; connect-src 'self'; img-src 'self' blob:; object-src 'none'; base-uri 'none'"});
    res.end(req.method==='HEAD'?undefined:content);
  } catch {res.writeHead(404);res.end('Not found');}
});
const port=Number(process.env.MOONCDF_PORT??8787);
server.on('error',error=>{console.error(error.message);process.exitCode=1;});
server.listen(port,'127.0.0.1',()=>console.log(`MoonCDF: http://127.0.0.1:${port} (Ctrl+C to stop)`));
