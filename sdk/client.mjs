/** Host transport only. All CDF layout, types, slicing and CF logic run in MoonBit. */
export class MoonCDFError extends Error {
  constructor(code,message,options) {
    super(message,options);
    this.name='MoonCDFError';
    this.code=code;
  }
}

const MAX_FILE=64*1024*1024;
function encode(bytes) {
  if(!(bytes instanceof Uint8Array)) throw new MoonCDFError('INVALID','file must be Uint8Array');
  if(bytes.byteLength>MAX_FILE) throw new MoonCDFError('LIMIT','file exceeds 64 MiB');
  if(typeof Buffer!=='undefined') return Buffer.from(bytes.buffer,bytes.byteOffset,bytes.byteLength).toString('base64');
  const chunks=[];
  for(let i=0;i<bytes.length;i+=16384) chunks.push(String.fromCharCode(...bytes.subarray(i,i+16384)));
  return btoa(chunks.join(''));
}

function decode(encoded) {
  if(typeof Buffer!=='undefined') return Uint8Array.from(Buffer.from(encoded,'base64'));
  const text=atob(encoded);
  return Uint8Array.from(text,c=>c.charCodeAt(0));
}

function serialize(request) {
  try {
    const text=JSON.stringify(request,function(key,value){
      // JSON.stringify normally erases the sign of -0. Keep its finite value
      // through an explicit token understood by the MoonBit numeric boundary.
      if(Object.is(value,-0)) return '-0';
      if(typeof value==='number' && !Number.isFinite(value)) {
        throw new MoonCDFError('INVALID','Nonfinite numbers require explicit raw strings; use null for intentional missing values');
      }
      if((value===undefined && Array.isArray(this)) || typeof value==='function' || typeof value==='symbol') {
        throw new MoonCDFError('INVALID','Unsupported JSON value; array holes and undefined elements cannot represent missing data');
      }
      return typeof value==='bigint'?value.toString():value;
    });
    if(typeof text!=='string') throw new MoonCDFError('INVALID','request must be a JSON value');
    if(text.length>96*1024*1024) throw new MoonCDFError('LIMIT','request exceeds 96 MiB');
    return text;
  } catch(cause) {
    if(cause instanceof MoonCDFError) throw cause;
    throw new MoonCDFError('INVALID','request must be serializable JSON',{cause});
  }
}

/** Create one engine. No automatic fallback; caller controls the execution backend. */
export async function createMoonCDF({backend='js',jsModuleURL=new URL('./bridge.js',import.meta.url),wasmURL=new URL('./mooncdf.wasm',import.meta.url),wasmBytes}={}) {
  let engine;
  try {
    if(backend==='js') engine=await import(String(jsModuleURL));
    else if(backend==='wasm-gc') {
      const bytes=wasmBytes ?? new Uint8Array(await (await fetch(wasmURL)).arrayBuffer());
      const instantiated=await WebAssembly.instantiate(bytes,{}, {builtins:['js-string'],importedStringConstants:'_'});
      engine=instantiated.instance.exports;
    } else throw new MoonCDFError('INVALID','backend must be js or wasm-gc');
  } catch(cause) {
    if(cause instanceof MoonCDFError) throw cause;
    throw new MoonCDFError('ENGINE_LOAD',`Cannot load ${backend} engine`,{cause});
  }
  if(typeof engine.run_json!=='function') throw new MoonCDFError('ENGINE_LOAD','Artifact lacks run_json export');
  const request=payload=>{
    const response=JSON.parse(engine.run_json(serialize(payload)));
    if(!response.ok) throw new MoonCDFError(response.error.code,response.error.message);
    if(response.file!==undefined) return decode(response.file);
    const {ok,...result}=response;
    return result;
  };
  const fileRequest=(op,bytes,options={})=>{
    // Operation and source cannot be overridden by an options object.
    if(!options || typeof options!=='object' || Array.isArray(options)) throw new MoonCDFError('INVALID','options must be an object');
    return request({...options,op,file:encode(bytes)});
  };
  return Object.freeze({
    backend,
    request,
    inspect:bytes=>fileRequest('inspect',bytes).metadata,
    read:(bytes,variable,options={})=>fileRequest('read',bytes,{...options,variable}),
    stats:(bytes,variable,options={})=>fileRequest('stats',bytes,{...options,variable}),
    reduce:(bytes,variable,axes,reduction='mean',options={})=>fileRequest('reduce',bytes,{...options,variable,axes,reduction}),
    coordinateWindow:(bytes,dimension,lower,upper,stride=1)=>fileRequest('range',bytes,{dimension,lower,upper,stride}).selection,
    times:(bytes,variable)=>fileRequest('times',bytes,{variable}).values,
    dates:(bytes,variable,options={})=>fileRequest('dates',bytes,{...options,variable}),
    text:(bytes,variable,options={})=>fileRequest('text',bytes,{...options,variable}),
    encodeText:(values,shape,width,encoding='utf-8')=>request({op:'text_encode',values,shape,width,encoding}),
    flags:(bytes,variable,options={})=>fileRequest('flags',bytes,{...options,variable}),
    scan:(bytes,variable,tileValues=65536)=>fileRequest('scan',bytes,{variable,tile_values:tileValues}).summary,
    histogram:(bytes,variable,edges,tileValues=65536)=>fileRequest('histogram',bytes,{variable,edges,tile_values:tileValues}),
    csv:(bytes,variable,options={})=>fileRequest('csv',bytes,{...options,variable}).csv,
    parseCSV:(text,dtype,shape,options={})=>request({...options,op:'csv_parse',text,dtype,shape}),
    importCSV:(bytes,variable,text,options={})=>fileRequest('csv_import',bytes,{...options,variable,text}),
    project:(bytes,names,includeDependencies=true)=>fileRequest('project',bytes,{names,include_dependencies:includeDependencies}),
    withVariable:(bytes,definition,replace=false)=>fileRequest('add_variable',bytes,{definition,replace}),
    variableAttributes:(bytes,variable,attributes)=>fileRequest('variable_attributes',bytes,{variable,attributes}),
    encode:document=>request({op:'encode',document}),
    subset:(bytes,selections)=>fileRequest('subset',bytes,{selections}),
    append:(bytes,records,batches)=>fileRequest('append',bytes,{records,batches}),
    replace:(bytes,variable,values,options={})=>fileRequest('replace',bytes,{...options,variable,values}),
    concatenate:files=>{
      if(!Array.isArray(files) || files.length<1 || files.length>64) throw new MoonCDFError('INVALID','concatenation requires 1..64 files');
      if(files.reduce((sum,bytes)=>sum+(bytes?.byteLength??Infinity),0)>MAX_FILE) throw new MoonCDFError('LIMIT','combined files exceed 64 MiB');
      return request({op:'concatenate',files:files.map(encode)});
    },
    convert:(bytes,format)=>fileRequest('convert',bytes,{format}),
    attributes:(bytes,attributes)=>fileRequest('attributes',bytes,{attributes}),
    decodeTimes:(values,units,calendar='standard')=>request({op:'time',values,units,calendar}).values,
  });
}
