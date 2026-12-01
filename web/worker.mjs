import {createMoonCDF} from './client.mjs';
let engine,file;
self.onmessage=async ({data})=>{
  const {id,op}=data;
  try {
    let result;
    switch(op) {
      case 'init': engine=await createMoonCDF({backend:data.backend}); result={backend:engine.backend};break;
      case 'open':
        if(data.file.byteLength>8*1024*1024) throw Error('工作台文件上限为 8 MiB');
        result=engine.inspect(data.file);file=data.file;break;
      case 'read': {
        const view=data.view??'read';
        if(!['read','text','flags','dates'].includes(view)) throw Error('未知数据视图');
        result=engine[view](file,data.variable,data.options);break;
      }
      case 'subset': result=engine.subset(file,data.selections);break;
      case 'project': result=engine.subset(engine.project(file,[data.variable]),data.selections);break;
      case 'csv': result=engine.csv(file,data.variable,data.options);break;
      case 'csv_import': result=engine.importCSV(file,data.variable,data.text,data.options);break;
      case 'scan': result=engine.scan(file,data.variable);break;
      case 'times': result=engine.times(file,data.variable);break;
      default: throw Error('未知工作台操作');
    }
    self.postMessage({id,ok:true,result},result instanceof Uint8Array?[result.buffer]:[]);
  } catch(error) { self.postMessage({id,ok:false,error:`${error.code??'WORKBENCH'}: ${error.message}`}); }
};
