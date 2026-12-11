export type Format='CDF-1'|'CDF-2'|'CDF-5';
export type DataType='i1'|'char'|'i2'|'i4'|'f4'|'f8'|'u1'|'u2'|'u4'|'i8'|'u8';
export type Integer=number|string|bigint;
export type RawValue=number|string|bigint;
export type Attribute={name:string;text:string}|{name:string;dtype:DataType;values:RawValue[]};
export interface Document {
  format:Format;
  dimensions:{name:string;length:Integer;unlimited?:boolean}[];
  attributes?:Attribute[];
  variables:{name:string;dtype:DataType;dimensions:string[];attributes?:Attribute[];values?:RawValue[]}[];
}
export interface Section { start?:Integer[];count?:Integer[];stride?:Integer[]; }
export interface ReadOptions extends Section {physical?:boolean;axes?:number[];}
export interface ReadResult {shape:string[];dtype?:DataType;values:(number|string|null)[];summary?:Summary;outside_valid_range?:number;nonfinite?:number;}
export interface Summary {count:number;missing:number;marked_missing:number;outside_valid_range:number;nonfinite:number;minimum:number|null;maximum:number|null;mean:number|null;population_stddev:number|null;}
export interface VariableInfo {name:string;dtype:DataType;dimensions:string[];shape:string[];offset:string;record:boolean;attributes:Attribute[];}
export interface Metadata {format:Format;records:string;streaming:boolean;header_bytes:number;record_bytes:string;dimensions:{name:string;length:string;unlimited:boolean}[];variables:VariableInfo[];attributes:Attribute[];}
export interface Selection {dimension:string;start:Integer;count:Integer;stride?:Integer;}
export interface Batch {variable:string;values:RawValue[];}
export class MoonCDFError extends Error {code:string;constructor(code:string,message:string,options?:ErrorOptions);}
export interface MoonCDF {
  readonly backend:'js'|'wasm-gc';
  request(payload:unknown):unknown;
  inspect(file:Uint8Array):Metadata;
  read(file:Uint8Array,variable:string,options?:ReadOptions):ReadResult;
  stats(file:Uint8Array,variable:string,options?:Section):{summary:Summary;outside_valid_range:number;nonfinite:number};
  times(file:Uint8Array,variable:string):(string|null)[];
  dates(file:Uint8Array,variable:string,options?:Section):{shape:string[];values:(string|null)[]};
  text(file:Uint8Array,variable:string,options?:Section & {encoding?:'utf-8'|'latin-1';trim_spaces?:boolean}):{shape:string[];width:number;values:string[]};
  encodeText(values:string[],shape:Integer[],width:Integer,encoding?:'utf-8'|'latin-1'):{dtype:'char';shape:string[];values:number[]};
  flags(file:Uint8Array,variable:string,options?:Section):{shape:string[];meanings:string[];values:(string[]|null)[]};
  scan(file:Uint8Array,variable:string,tileValues?:number):Summary;
  histogram(file:Uint8Array,variable:string,edges:number[],tileValues?:number):{edges:number[];counts:string[];underflow:string;overflow:string;missing:string;samples:string};
  csv(file:Uint8Array,variable:string,options?:Section):string;
  parseCSV(text:string,dtype:DataType,shape:Integer[],options?:{start?:Integer[];stride?:Integer[]}):ReadResult;
  importCSV(file:Uint8Array,variable:string,text:string,options?:Section):Uint8Array;
  project(file:Uint8Array,names:string[],includeDependencies?:boolean):Uint8Array;
  withVariable(file:Uint8Array,definition:Document['variables'][number],replace?:boolean):Uint8Array;
  variableAttributes(file:Uint8Array,variable:string,attributes:Attribute[]):Uint8Array;
  reduce(file:Uint8Array,variable:string,axes:number[],reduction?:'mean'|'min'|'max'|'sum'|'count'|'stddev',options?:Section & {keep_dimensions?:boolean}):{shape:string[];values:(number|null)[];counts:number[]};
  coordinateWindow(file:Uint8Array,dimension:string,lower:number,upper:number,stride?:Integer):Selection;
  encode(document:Document):Uint8Array;
  subset(file:Uint8Array,selections:Selection[]):Uint8Array;
  append(file:Uint8Array,records:Integer,batches:Batch[]):Uint8Array;
  replace(file:Uint8Array,variable:string,values:(RawValue|null)[],options?:Section & {physical?:boolean}):Uint8Array;
  concatenate(files:Uint8Array[]):Uint8Array;
  convert(file:Uint8Array,format:Format):Uint8Array;
  attributes(file:Uint8Array,attributes:Attribute[]):Uint8Array;
  decodeTimes(values:number[],units:string,calendar?:string):string[];
}
export function createMoonCDF(options?:{backend?:'js'|'wasm-gc';jsModuleURL?:URL|string;wasmURL?:URL|string;wasmBytes?:Uint8Array}):Promise<MoonCDF>;
