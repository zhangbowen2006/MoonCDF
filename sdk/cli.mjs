#!/usr/bin/env node
import {readFile,open,stat} from 'node:fs/promises';
import path from 'node:path';
import {createMoonCDF,MoonCDFError} from './client.mjs';

const maxInputBytes=64*1024*1024;
const help=`MoonCDF 0.1.8 — local NetCDF Classic operations
  inspect INPUT.nc
  read INPUT.nc VARIABLE [--section slice.json] [--physical]
  stats INPUT.nc VARIABLE [--section slice.json]
  range INPUT.nc DIMENSION LOWER UPPER
  reduce INPUT.nc VARIABLE AXES.json mean|min|max|sum|count|stddev [--section slice.json]
  times INPUT.nc VARIABLE
  text INPUT.nc VARIABLE [--section slice.json]
  flags INPUT.nc VARIABLE [--section slice.json]
  scan INPUT.nc VARIABLE
  histogram INPUT.nc VARIABLE EDGES.json
  project INPUT.nc NAMES.json OUTPUT.nc
  csv-import INPUT.nc VARIABLE RAW.csv OUTPUT.nc [--section slice.json]
  add-variable INPUT.nc DEFINITION.json OUTPUT.nc
  replace-variable INPUT.nc DEFINITION.json OUTPUT.nc
  attributes INPUT.nc ATTRIBUTES.json OUTPUT.nc
  variable-attributes INPUT.nc VARIABLE ATTRIBUTES.json OUTPUT.nc
  encode DOCUMENT.json OUTPUT.nc
  subset INPUT.nc SELECTIONS.json OUTPUT.nc
  append INPUT.nc BATCH.json OUTPUT.nc
  replace INPUT.nc VARIABLE PATCH.json OUTPUT.nc
  concatenate OUTPUT.nc INPUT1.nc INPUT2.nc [...]
  convert INPUT.nc CDF-1|CDF-2|CDF-5 OUTPUT.nc
  csv INPUT.nc VARIABLE OUTPUT.csv [--section slice.json] [--physical]
Options: --backend js|wasm-gc (default js)
Outputs are created exclusively: existing files are never overwritten.
Sections contain start/count/stride arrays in stored dimension order.
Batch: {records: N, batches: [{variable: NAME, values: [...]}]}
Patch: {start: [...], count: [...], values: [...], physical?: true}
Raw integer values in JSON are returned as decimal strings.
`;

async function bytes(filename,budget=maxInputBytes) {
  const validate=info=>{
    if(!info.isFile() || info.size>budget) throw new MoonCDFError('LIMIT','input must be a regular file within the remaining 64 MiB input budget');
  };
  validate(await stat(filename));
  const handle=await open(filename,'r');
  try {
    const info=await handle.stat();
    validate(info);
    // Bound the read by the checked size, with one extra byte to detect growth.
    const result=new Uint8Array(info.size+1);
    let length=0;
    while(length<result.length) {
      const {bytesRead}=await handle.read(result,length,result.length-length,null);
      if(bytesRead===0) break;
      length+=bytesRead;
    }
    if(length!==info.size) throw new MoonCDFError('INVALID','input size changed while reading');
    return result.subarray(0,length);
  } finally { await handle.close(); }
}
function strictJSON(text) {
  // Scan structural tokens before the native parser can overwrite duplicate
  // keys. Skip string contents and compare decoded keys within each object.
  const structure=/["{}\[\],]/g;
  const stringMarks=/["\\]/g;
  const stack=[];
  const invalid=message=>new MoonCDFError('INVALID_JSON',message);
  for(let token; (token=structure.exec(text));) {
    const symbol=token[0];
    const scope=stack.at(-1);
    if(symbol==='{' || symbol==='[') {
      stack.push(symbol==='{'?{kind:symbol,keys:new Set(),expectKey:true}:{kind:symbol});
      if(stack.length>32) throw invalid('JSON nesting depth exceeds 32');
    } else if(symbol==='}' || symbol===']') {
      if(scope?.kind!==(symbol==='}'?'{':'[')) throw invalid('mismatched JSON containers');
      stack.pop();
    } else if(symbol===',') {
      if(scope?.kind==='{') scope.expectKey=true;
    } else {
      stringMarks.lastIndex=structure.lastIndex;
      let mark;
      while((mark=stringMarks.exec(text)) && mark[0]==='\\') stringMarks.lastIndex++;
      if(!mark) throw invalid('unterminated JSON string');
      structure.lastIndex=stringMarks.lastIndex;
      if(scope?.expectKey) {
        const key=JSON.parse(text.slice(token.index,structure.lastIndex));
        if(scope.keys.has(key)) throw invalid('duplicate JSON key: '+key);
        scope.keys.add(key);
        scope.expectKey=false;
      }
    }
  }
  return JSON.parse(text,(_key,value,context)=>{
    if(typeof value!=='number') return value;
    if(!Number.isFinite(value)) throw invalid('JSON number must be finite');
    // The SDK serializes this token verbatim for the MoonBit field validator.
    return context.source===String(value)?value:JSON.rawJSON(context.source);
  });
}
async function json(filename) {
  const data=await bytes(filename);
  try {
    return strictJSON(new TextDecoder('utf-8',{fatal:true}).decode(data));
  } catch(error) {
    if(error instanceof MoonCDFError) throw error;
    throw new MoonCDFError('INVALID_JSON',error.message,{cause:error});
  }
}
async function save(filename,content) {
  // The transformation is complete before we create a destination file.
  const handle=await open(filename,'wx');
  try { await handle.writeFile(content); await handle.sync(); }
  finally { await handle.close(); }
  console.log(`Created ${path.resolve(filename)}`);
}
function csvField(value) {
  const text=value===null?'':String(value);
  return /[",\r\n]/.test(text)?`"${text.replaceAll('"','""')}"`:text;
}
function longCSV(result,options) {
  const shape=result.shape.map(Number),columns=shape.map((_,i)=>`axis_${i}`);
  // Match the raw CSV budgets in MoonBit's block_csv, including its header.
  if(result.values.length>100000) throw new MoonCDFError('LIMIT','CSV output exceeds 100,000 data rows');
  if((result.values.length+1)*(shape.length+1)>1000000) throw new MoonCDFError('LIMIT','CSV header and data exceed one million cells');
  const lines=[[...columns,'value'].join(',')];
  // The library read has already validated each coordinate as an exact integer.
  const coordinate=value=>BigInt(JSON.isRawJSON(value)?Number(value.rawJSON):value);
  const start=shape.map((_,axis)=>coordinate(options.start?.[axis]??0));
  const stride=shape.map((_,axis)=>coordinate(options.stride?.[axis]??1));
  let length=Buffer.byteLength(lines[0])+2;
  for(let index=0;index<result.values.length;index++) {
    let remainder=index;
    const coordinates=new Array(shape.length);
    for(let i=shape.length-1;i>=0;i--) {coordinates[i]=remainder%shape[i];remainder=Math.floor(remainder/shape[i]);}
    const original=coordinates.map((n,axis)=>start[axis]+BigInt(n)*stride[axis]);
    const line=[...original,result.values[index]].map(csvField).join(',');
    length+=Buffer.byteLength(line)+2;
    if(length>16*1024*1024) throw new MoonCDFError('LIMIT','CSV output exceeds 16 MiB');
    lines.push(line);
  }
  return lines.join('\r\n')+'\r\n';
}

try {
  const args=process.argv.slice(2);
  let options={};
  let backend='js',section;
  const positional=[];
  for(let i=0;i<args.length;i++) {
    const arg=args[i];
    if(arg==='--backend' || arg==='--section') {
      const value=args[++i];
      if(!value || value.startsWith('--')) throw Error(`${arg} requires a value`);
      if(arg==='--backend') backend=value; else section=value;
    } else if(arg==='--physical') options.physical=true;
    else if(arg.startsWith('--') && arg!=='--help') throw Error(`Unknown option ${arg}`);
    else positional.push(arg);
  }
  if(!positional.length || positional[0]==='--help') {console.log(help);process.exit(0);}
  const [command,...p]=positional;
  if(section) {
    const slice=await json(section);
    if(command==='csv' && (!slice || typeof slice!=='object' || Array.isArray(slice) ||
      Object.keys(slice).some(key=>!['start','count','stride'].includes(key)))) {
      throw new MoonCDFError('INVALID','CSV section must be an object with only start, count and stride');
    }
    options={...options,...slice};
  }
  const engineOptions={backend};
  if(backend==='wasm-gc') engineOptions.wasmBytes=new Uint8Array(await readFile(new URL('./mooncdf.wasm',import.meta.url)));
  const engine=await createMoonCDF(engineOptions);
  const sectionCommands=['read','stats','text','flags','reduce','csv','csv-import'];
  if(section && !sectionCommands.includes(command)) throw Error(`${command} does not accept --section`);
  if(options.physical && !['read','csv'].includes(command)) throw Error(`${command} does not accept --physical`);
  function arity(length) {if(p.length!==length) throw Error(`${command} expects ${length} arguments; see --help`);}
  function print(result) {console.log(JSON.stringify(result,null,2));}
  switch(command) {
    case 'inspect': arity(1);print(engine.inspect(await bytes(p[0])));break;
    case 'read': arity(2);print(engine.read(await bytes(p[0]),p[1],options));break;
    case 'stats': arity(2);print(engine.stats(await bytes(p[0]),p[1],options));break;
    case 'range': arity(4);print(engine.coordinateWindow(await bytes(p[0]),p[1],Number(p[2]),Number(p[3])));break;
    case 'reduce': arity(4);print(engine.reduce(await bytes(p[0]),p[1],await json(p[2]),p[3],options));break;
    case 'times': arity(2);print(engine.times(await bytes(p[0]),p[1]));break;
    case 'text': arity(2);print(engine.text(await bytes(p[0]),p[1],options));break;
    case 'flags': arity(2);print(engine.flags(await bytes(p[0]),p[1],options));break;
    case 'scan': arity(2);print(engine.scan(await bytes(p[0]),p[1]));break;
    case 'histogram':
      arity(3);print(engine.histogram(await bytes(p[0]),p[1],await json(p[2])));break;
    case 'project':
      arity(3);await save(p[2],engine.project(await bytes(p[0]),await json(p[1])));break;
    case 'csv-import': {
      arity(4);
      const csv=await bytes(p[2]);
      if(csv.length>16*1024*1024) throw Error('CSV exceeds 16 MiB');
      const text=new TextDecoder('utf-8',{fatal:true}).decode(csv);
      const output=engine.importCSV(await bytes(p[0]),p[1],text,options);
      await save(p[3],output);break;
    }
    case 'add-variable':
    case 'replace-variable': {
      arity(3);
      const output=engine.withVariable(await bytes(p[0]),await json(p[1]),command==='replace-variable');
      await save(p[2],output);break;
    }
    case 'attributes':
      arity(3);await save(p[2],engine.attributes(await bytes(p[0]),await json(p[1])));break;
    case 'variable-attributes':
      arity(4);await save(p[3],engine.variableAttributes(await bytes(p[0]),p[1],await json(p[2])));break;
    case 'encode': arity(2);await save(p[1],engine.encode(await json(p[0])));break;
    case 'subset': arity(3);await save(p[2],engine.subset(await bytes(p[0]),await json(p[1])));break;
    case 'append': {
      arity(3);const batch=await json(p[1]);
      await save(p[2],engine.append(await bytes(p[0]),batch.records,batch.batches));break;
    }
    case 'replace': {
      arity(4);const {values,...selection}=await json(p[2]);
      await save(p[3],engine.replace(await bytes(p[0]),p[1],values,selection));break;
    }
    case 'concatenate': {
      if(p.length<3) throw Error('concatenate needs output and at least two inputs');
      if(p.length>65) throw new MoonCDFError('INVALID','concatenate accepts at most 64 input files');
      const inputs=[];
      let remaining=maxInputBytes;
      for(const filename of p.slice(1)) {
        const input=await bytes(filename,remaining);
        remaining-=input.length;
        inputs.push(input);
      }
      await save(p[0],engine.concatenate(inputs));break;
    }
    case 'convert': arity(3);await save(p[2],engine.convert(await bytes(p[0]),p[1]));break;
    case 'csv': arity(3);await save(p[2],options.physical?longCSV(engine.read(await bytes(p[0]),p[1],options),options):engine.csv(await bytes(p[0]),p[1],options));break;
    default: throw Error(`Unknown command ${command}; see --help`);
  }
} catch(error) {
  console.error(`${error.code??'CLI'}: ${error.message}`);
  process.exitCode=1;
}
