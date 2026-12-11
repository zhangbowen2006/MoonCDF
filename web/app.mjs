const $=id=>document.getElementById(id);
let worker,serial=0,metadata,currentVariable,lastResult,source;
let busy=false,ready=false,operationId=0;
const pending=new Map();
function status(text,error=false) {$('status').textContent=text;$('status').classList.toggle('error',error);}
function resetWorker() {
  worker?.terminate();
  for(const {reject} of pending.values()) reject(Error('计算已取消'));
  pending.clear();
  worker=new Worker('./worker.mjs',{type:'module'});
  worker.onmessage=({data})=>{
    const task=pending.get(data.id);
    if(!task) return;
    pending.delete(data.id);
    data.ok?task.resolve(data.result):task.reject(Error(data.error));
  };
  worker.onerror=()=>{
    ready=false;
    for(const {reject} of pending.values()) reject(Error('工作线程加载失败，请检查浏览器兼容性'));
    pending.clear();
    updateControls();
  };
}
function call(op,options={}) {
  const id=++serial;
  return new Promise((resolve,reject)=>{
    pending.set(id,{resolve,reject});
    try {worker.postMessage({id,op,...options});}
    catch(error) {pending.delete(id);reject(error);}
  });
}
function updateControls() {
  for(const control of document.querySelectorAll('button,input,select')) {
    if(control.id==='cancel') continue;
    const needsVariable=control.id==='view' || control.closest('#slice');
    control.disabled=busy || (!ready && control.id!=='backend') || (needsVariable && !currentVariable);
  }
  $('export-csv').disabled=busy || !ready || !lastResult;
  $('physical').disabled=busy || !ready || !currentVariable || currentVariable.dtype==='char' || $('view').value!=='read';
  $('cancel').hidden=!busy;
}
async function action(callback,{restart=false}={}) {
  if(busy && !restart) return;
  const id=++operationId;
  busy=true;updateControls();
  const task={wait:async promise=>{
    const value=await promise;
    if(id!==operationId) throw Error('计算已取消');
    return value;
  }};
  try {await callback(task);}
  catch(error) {if(id===operationId) status(error.message,true);}
  finally {if(id===operationId) {busy=false;updateControls();}}
}
async function initialize(task) {
  ready=false;
  resetWorker();
  await task.wait(call('init',{backend:$('backend').value}));
  if(source) showFile(await task.wait(call('open',{file:source})));
  ready=true;
  $('file').value='';
  status(source?'引擎已就绪，已恢复原文件。':'引擎已就绪。选择一个本地 NetCDF Classic 文件。');
}
$('cancel').onclick=()=>action(initialize,{restart:true});
$('backend').onchange=()=>action(initialize);
$('file').onchange=()=>action(async task=>{
  const file=$('file').files[0];if(!file) return;
  if(file.size>8*1024*1024) throw Error('文件超过工作台 8 MiB 上限；库和 CLI 支持 64 MiB');
  status('读取文件头…');
  const candidate=new Uint8Array(await task.wait(file.arrayBuffer()));
  const result=await task.wait(call('open',{file:candidate}));
  source=candidate;
  showFile(result);status(`已打开 ${file.name}，${file.size.toLocaleString()} 字节。`);
});
function element(tag,text) {const node=document.createElement(tag);node.textContent=text;return node;}
function metric(label,value) {
  const div=element('div','');div.className='metric';div.append(element('strong',value),element('span',label));return div;
}
function describe(node,entries) {
  node.replaceChildren();
  for(const [label,value] of entries) node.append(element('dt',label),element('dd',value));
}
function attributes(values) {
  return values.map(a=>{
    let text=a.values.length>64?`${a.values.length} 个值`:JSON.stringify(a.values);
    if(a.dtype==='char' && a.values.length<4096) {
      try {text=new TextDecoder('utf-8',{fatal:true}).decode(Uint8Array.from(a.values));} catch { /* Binary char attribute remains explicit bytes. */ }
    }
    return [a.name,`${a.dtype} · ${text}`];
  });
}
function showFile(result) {
  metadata=result;currentVariable=null;lastResult=null;
  $('workspace').hidden=false;$('result').hidden=true;
  for(const id of ['details','axes','statistics','table-head','table-body','preview-note']) $(id).replaceChildren();
  $('import-csv').value='';
  $('summary').replaceChildren(metric('格式',result.format),metric('记录数',result.records),metric('变量数',result.variables.length));
  describe($('attributes'),attributes(result.attributes));
  $('variables').replaceChildren();
  for(const variable of result.variables) {
    const button=element('button',`${variable.name} · ${variable.dtype}`);
    button.onclick=()=>{if(!busy) selectVariable(variable);};
    button.dataset.variable=variable.name;$('variables').append(button);
  }
  if(result.variables.length) selectVariable(result.variables[0]);
  else {$('slice').hidden=true;$('name').textContent='文件中没有变量';}
}
function selectVariable(variable) {
  currentVariable=variable;lastResult=null;$('export-csv').disabled=true;$('result').hidden=true;$('slice').hidden=false;
  for(const button of $('variables').children) button.classList.toggle('active',button.dataset.variable===variable.name);
  $('name').textContent=variable.name;
  describe($('details'),[['维度顺序',variable.dimensions.join(' × ')||'标量'],...attributes(variable.attributes)]);
  $('physical').disabled=variable.dtype==='char';
  if(variable.dtype==='char') $('physical').checked=false;
  const hasAttribute=name=>variable.attributes.some(a=>a.name===name);
  $('view').value=variable.dtype==='char' && variable.shape.length?'text':hasAttribute('flag_meanings')?'flags':hasAttribute('calendar')?'dates':'read';
  $('axes').replaceChildren();
  variable.shape.forEach((length,axis)=>{
    const row=document.createElement('tr');
    row.append(element('td',variable.dimensions[axis]),element('td',length));
    for(const [key,value,min] of [['start',0,0],['count',Number(length),0],['stride',1,1]]) {
      const input=document.createElement('input');input.type='number';input.min=min;input.step=1;input.value=value;input.dataset.axis=axis;input.dataset.key=key;
      input.setAttribute('aria-label',`${variable.dimensions[axis]} ${key}`);
      const cell=document.createElement('td');cell.append(input);row.append(cell);
    }
    $('axes').append(row);
  });
  updateControls();
}
$('view').onchange=()=>{
  lastResult=null;$('result').hidden=true;updateControls();
};
function selection() {
  if(!currentVariable) throw Error('请选择变量');
  const result={start:[],count:[],stride:[]};
  for(const input of $('axes').querySelectorAll('input')) {
    const n=Number(input.value);
    if(input.value==='' || !Number.isSafeInteger(n)) throw Error('切片参数必须是安全整数');
    result[input.dataset.key][Number(input.dataset.axis)]=n;
  }
  if(result.count.reduce((a,b)=>a*b,1)>100000) throw Error('预览超过 100,000 个值，请减小切片数量或增大步长');
  return result;
}
$('slice').onsubmit=event=>{
  event.preventDefault();
  action(async task=>{
    status('计算切片…');
    const options=selection(),view=$('view').value;
    if(view==='read') options.physical=$('physical').checked;
    const result=await task.wait(call('read',{variable:currentVariable.name,options,view}));
    const dimensions=view==='text'?currentVariable.dimensions.slice(0,-1):currentVariable.dimensions;
    lastResult={...result,start:options.start,stride:options.stride,dimensions};
    showResult(result);$('export-csv').disabled=false;status(`切片完成：${result.values.length.toLocaleString()} 个值。`);
  });
};
function indices(index,shape) {
  const result=new Array(shape.length);
  for(let axis=shape.length-1;axis>=0;axis--) {result[axis]=index%shape[axis];index=Math.floor(index/shape[axis]);}
  return result;
}
function showResult(result) {
  $('result').hidden=false;
  const summary=result.summary;
  $('statistics').replaceChildren(...(summary?[metric('有效值',summary.count),metric('缺失 / 无效',summary.missing),metric('均值',summary.mean===null?'—':summary.mean.toLocaleString('zh-CN',{maximumSignificantDigits:7}))]:[metric('原始值',result.values.length)]));
  const header=document.createElement('tr');
  for(const name of [...lastResult.dimensions,'value']) header.append(element('th',name));
  $('table-head').replaceChildren(header);$('table-body').replaceChildren();
  const shape=result.shape.map(Number);
  for(let i=0;i<Math.min(200,result.values.length);i++) {
    const row=document.createElement('tr');
    const coords=indices(i,shape).map((n,axis)=>lastResult.start[axis]+n*lastResult.stride[axis]);
    for(const value of [...coords,result.values[i]??'缺失']) row.append(element('td',value));
    $('table-body').append(row);
  }
  $('preview-note').textContent=`表格显示前 ${Math.min(200,result.values.length)} 行，CSV 包含整个所选切片。坐标为原文件的索引。`;
  drawHeatmap(result);
}
function drawHeatmap(result) {
  const canvas=$('heatmap'),ctx=canvas.getContext('2d'),shape=result.shape.map(Number);
  const width=shape.at(-1)??1,height=shape.at(-2)??1;
  const values=result.values.slice(0,width*height);
  // Plot physical finite numbers only; exact raw integers may exceed IEEE-754.
  const valid=values.filter(v=>typeof v==='number' && Number.isFinite(v));
  canvas.hidden=valid.length===0 || width===0 || height===0;
  if(canvas.hidden) return;
  let min=Infinity,max=-Infinity;for(const n of valid) {min=Math.min(min,n);max=Math.max(max,n);}
  canvas.width=Math.max(1,Math.min(1024,width));canvas.height=Math.max(1,Math.min(512,height));
  const image=ctx.createImageData(canvas.width,canvas.height);
  for(let y=0;y<canvas.height;y++) for(let x=0;x<canvas.width;x++) {
    const v=values[Math.floor(y*height/canvas.height)*width+Math.floor(x*width/canvas.width)];
    if(typeof v!=='number' || !Number.isFinite(v)) continue;
    const t=max===min?.5:(v-min)/(max-min),offset=(y*canvas.width+x)*4;
    image.data[offset]=Math.round(30+210*t);image.data[offset+1]=Math.round(90+80*(1-Math.abs(t-.5)*2));image.data[offset+2]=Math.round(170-120*t);image.data[offset+3]=255;
  }
  ctx.putImageData(image,0,0);
}
function download(content,filename,type) {
  const url=URL.createObjectURL(new Blob([content],{type}));
  const a=document.createElement('a');a.href=url;a.download=filename;a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
}
$('export-cdf').onclick=()=>action(async task=>{
  const {start,count,stride}=selection();
  const selections=currentVariable.dimensions.map((dimension,axis)=>({dimension,start:start[axis],count:count[axis],stride:stride[axis]}));
  status('生成共享维度一致的区域文件…');
  const bytes=await task.wait(call('subset',{selections}));
  download(bytes,'subset.nc','application/octet-stream');status(`已生成区域文件，${bytes.length} 字节。`);
});
$('export-csv').onclick=()=>{
  if(busy || !ready || !lastResult) return;
  const escape=value=>{const t=value===null?'':String(value);return /[",\r\n]/.test(t)?`"${t.replaceAll('"','""')}"`:t;};
  const lines=[[...lastResult.dimensions,'value'].map(escape).join(',')];
  for(let i=0;i<lastResult.values.length;i++) {
    const coordinates=indices(i,lastResult.shape.map(Number)).map((n,axis)=>lastResult.start[axis]+n*lastResult.stride[axis]);
    lines.push([...coordinates,lastResult.values[i]].map(escape).join(','));
  }
  download(lines.join('\r\n')+'\r\n','slice.csv','text/csv;charset=utf-8');
};
$('project').onclick=()=>action(async task=>{
  const {start,count,stride}=selection();
  const selections=currentVariable.dimensions.map((dimension,axis)=>({dimension,start:start[axis],count:count[axis],stride:stride[axis]}));
  const bytes=await task.wait(call('project',{variable:currentVariable.name,selections}));
  download(bytes,'variable-region.nc','application/octet-stream');
  status('已生成此变量、维度坐标及已声明 CF 依赖的区域文件。');
});
$('raw-csv').onclick=()=>action(async task=>{
  const text=await task.wait(call('csv',{variable:currentVariable.name,options:selection()}));
  download(text,'raw-slice.csv','text/csv;charset=utf-8');
  status('已导出原始 CSV。可编辑 value 列，再从回灌入口生成新文件。请保留坐标列和顺序。');
});
$('import-csv').onchange=()=>action(async task=>{
  const file=$('import-csv').files[0];
  if(!file) return;
  if(file.size>16*1024*1024) throw Error('CSV 文件上限为 16 MiB');
  const text=new TextDecoder('utf-8',{fatal:true}).decode(await task.wait(file.arrayBuffer()));
  const bytes=await task.wait(call('csv_import',{variable:currentVariable.name,options:selection(),text}));
  download(bytes,'edited.nc','application/octet-stream');
  status('回灌验证完成，已生成 edited.nc。当前打开的数据仍为原文件。');
});
$('scan').onclick=()=>action(async task=>{
  status('分块扫描整个变量…');
  const summary=await task.wait(call('scan',{variable:currentVariable.name}));
  const mean=summary.mean===null?'—':summary.mean.toLocaleString('zh-CN',{maximumSignificantDigits:7});
  status(`整个变量：有效 ${summary.count}，缺失或无效 ${summary.missing}，均值 ${mean}。`);
});
action(initialize);
