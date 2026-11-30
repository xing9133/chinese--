package io.poetryatlas.poetry_atlas

import android.database.sqlite.SQLiteDatabase
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.github.luben.zstd.ZstdInputStream
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.PriorityQueue
import java.util.concurrent.Executors
import org.json.JSONArray

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val dims = 1024
    private fun root() = File(getDatabasePath("poetryatlas.db").parentFile!!, "upstream").canonicalFile
    private fun checked(path: String): File {
        val f = File(path).canonicalFile
        require(f.path.startsWith(root().path + File.separator))
        return f
    }
    private fun ro(f: File) = SQLiteDatabase.openDatabase(f.path, null, SQLiteDatabase.OPEN_READONLY)
    private fun hex(b: ByteArray) = b.joinToString("") { "%02x".format(it.toInt() and 255) }
    private fun textHash(title: String, author: String, json: String): ByteArray {
        val parts = JSONArray(json)
        val text = buildString {
            append(title); append('\n'); append(author); append('\n')
            for (i in 0 until parts.length()) append(parts.getString(i))
        }
        val doc = if (text.codePointCount(0,text.length)>1500) text.substring(0,text.offsetByCodePoints(0,1500)) else text
        return MessageDigest.getInstance("SHA-256").digest(doc.toByteArray(Charsets.UTF_8)).copyOf(16)
    }
    private fun meta(db: SQLiteDatabase): Map<String,String> {
        val m=mutableMapOf<String,String>()
        db.rawQuery("SELECT key,value FROM meta",null).use { c -> while(c.moveToNext()) m[c.getString(0)]=c.getString(1) }
        require(m["format_version"]=="1" && m["text_version"]=="1" && m["quantization"]=="int8" && m["dims"]=="1024" && m["complete"]=="1")
        require(m["model"] in setOf("bge-m3","BAAI/bge-m3","Pro/BAAI/bge-m3","bge-m3:latest"))
        require((m["poem_count"]?.toIntOrNull()?:0) in 1..1000000)
        require(m["fingerprint"]?.matches(Regex("[a-f0-9]{64}"))==true)
        return m
    }
    private fun decompress(src: File,dst: File): Long {
        require(src.isFile && !dst.exists())
        require(dst.parentFile!!.usableSpace >= 600L*1024*1024) { "Insufficient space" }
        var total=0L
        try {
            ZstdInputStream(FileInputStream(src).buffered()).setLongMax(27).use { input ->
                FileOutputStream(dst).buffered().use { out ->
                    val buf=ByteArray(256*1024)
                    while(true) {
                        val n=input.read(buf); if(n<0) break
                        total+=n; require(total<=2L*1024*1024*1024)
                        out.write(buf,0,n)
                    }
                }
            }
            require(total>0)
            return total
        } catch(e: Exception) { dst.delete(); throw e }
    }
    private fun verify(vector: File,corpus: File): Map<String,Any> {
        ro(vector).use { v -> ro(corpus).use { p ->
            val m=meta(v)
            v.rawQuery("PRAGMA quick_check(1)",null).use { c -> require(c.moveToFirst() && c.getString(0)=="ok") }
            val digest=MessageDigest.getInstance("SHA-256")
            val id=ByteBuffer.allocate(8)
            var n=0
            v.rawQuery("SELECT id,text_hash,length(vector) FROM vectors ORDER BY id",null).use { vc ->
                p.rawQuery("SELECT p.id,p.title,COALESCE(a.name,''),p.content FROM poems_zh_hans p LEFT JOIN authors_zh_hans a ON a.id=p.author_id ORDER BY p.id",null).use { pc ->
                    while(vc.moveToNext()) {
                        require(pc.moveToNext() && vc.getLong(0)==pc.getLong(0)) { "Corpus IDs mismatch" }
                        val hash=textHash(pc.getString(1),pc.getString(2),pc.getString(3))
                        require(vc.getBlob(1).contentEquals(hash) && vc.getInt(2)==dims) { "Corpus hash mismatch" }
                        id.clear(); id.putLong(vc.getLong(0)); digest.update(id.array()); digest.update(hash); n++
                    }
                    require(!pc.moveToNext())
                }
            }
            require(n==m["poem_count"]!!.toInt() && hex(digest.digest())==m["fingerprint"]) { "Corpus fingerprint mismatch" }
            return mapOf("count" to n,"fingerprint" to m["fingerprint"]!!,"model" to m["model"]!!)
        } }
    }
    private data class Hit(val id:Long,val score:Int,val hash:ByteArray)
    // Scope uses upstream v0.8.0 type IDs and anthology bitmask, not AI guesses.
    private fun rank(vector:File,q:ByteArray,count:Int,fingerprint:String,limit:Int,scope:String="all",corpus:File?=null):List<Map<String,Any>> {
        require(q.size==dims && q.any{it.toInt()!=0} && limit in 1..1000)
        require(scope in setOf("all","poetry","core","balanced"))
        val order=compareBy<Hit>{it.score}.thenByDescending{it.id}
        val heap=PriorityQueue<Hit>(order)
        val core=PriorityQueue<Hit>(order)
        val coreLimit=maxOf(1,limit/4)
        fun offer(h:PriorityQueue<Hit>,cap:Int,id:Long,score:Int,hash:()->ByteArray) {
            val worst=h.peek()
            if(h.size<cap || (worst!=null && (score>worst.score || (score==worst.score && id<worst.id)))) {
                if(h.size>=cap) h.poll()
                h.offer(Hit(id,score,hash()))
            }
        }
        val corpusDb=if(scope=="all") null else ro(requireNotNull(corpus))
        try {
            val metadata=corpusDb?.rawQuery("SELECT id,type_id,anthology FROM poems_zh_hans ORDER BY id",null)
            try {
                ro(vector).use { db ->
                    val m=meta(db); require(m["fingerprint"]==fingerprint && m["poem_count"]!!.toInt()==count)
                    var scanned=0
                    db.rawQuery("SELECT id,vector,text_hash FROM vectors ORDER BY id",null).use { c ->
                        while(c.moveToNext()) {
                            val id=c.getLong(0)
                            scanned++
                            var marked=false
                            if(metadata!=null) {
                                require(metadata.moveToNext() && metadata.getLong(0)==id) { "Scope corpus IDs mismatch" }
                                val type=if(metadata.isNull(1)) -1 else metadata.getInt(1)
                                val poetry=type in 10..39 || type in 50..59 || type in 70..79
                                marked=metadata.getInt(2)>0
                                if(!poetry || (scope=="core" && !marked)) continue
                            }
                            val v=c.getBlob(1); require(v.size==dims)
                            var score=0
                            for(i in v.indices) score+=q[i].toInt()*v[i].toInt()
                            offer(heap,limit,id,score){c.getBlob(2)}
                            if(scope=="balanced" && marked) offer(core,coreLimit,id,score){c.getBlob(2)}
                        }
                    }
                    require(scanned==count && (metadata==null || !metadata.moveToNext()))
                }
            } finally { metadata?.close() }
        } finally { corpusDb?.close() }
        val descending=compareByDescending<Hit>{it.score}.thenBy{it.id}
        // Reserve a quarter of candidates for genuine anthology-marked poems,
        // then fill remaining slots by exact similarity; do not pad with duplicates.
        val selected=linkedMapOf<Long,Hit>()
        for(hit in core.sortedWith(descending)) selected[hit.id]=hit
        for(hit in heap.sortedWith(descending)) {
            if(selected.size>=limit) break
            selected.putIfAbsent(hit.id,hit)
        }
        return selected.values.sortedWith(descending).map { mapOf("id" to it.id,"score" to it.score,"hash" to it.hash) }
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"poetryatlas/release").setMethodCallHandler { call,result ->
            try {
                when(call.method) {
                    "appInfo" -> {
                        val info=packageManager.getPackageInfo(packageName,0)
                        @Suppress("DEPRECATION")
                        val code=if(Build.VERSION.SDK_INT>=28) info.longVersionCode else info.versionCode.toLong()
                        result.success(mapOf("name" to (info.versionName?:"unknown"),"code" to code))
                    }
                    "openRelease" -> {
                        val tag=call.argument<String>("tag")?:""
                        require(tag.matches(Regex("poetryatlas-v[0-9]+\\.[0-9]+\\.[0-9]+-build[0-9]+")))
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/xing9133/chinese--/releases/tag/"+tag)))
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch(e:Exception){result.error("RELEASE_ERROR","无法读取版本或打开发布页面",null)}
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"poetryatlas/vectors").setMethodCallHandler { call,result ->
            if(call.method !in setOf("decompress","verify","rank")) result.notImplemented()
            else worker.execute {
                try {
                    val answer:Any=when(call.method) {
                        "decompress" -> decompress(checked(call.argument<String>("src")!!),checked(call.argument<String>("dst")!!))
                        "verify" -> verify(checked(call.argument<String>("vector")!!),checked(call.argument<String>("corpus")!!))
                        else -> rank(checked(call.argument<String>("vector")!!),call.argument<ByteArray>("query")!!,call.argument<Int>("count")!!,call.argument<String>("fingerprint")!!,call.argument<Int>("limit")!!,call.argument<String>("scope")?:"all",call.argument<String>("corpus")?.let{checked(it)})
                    }
                    runOnUiThread { result.success(answer) }
                } catch(e:Exception) { runOnUiThread { result.error("VECTOR_ERROR",e.message?:"Vector operation failed",null) } }
                catch(e:LinkageError) { runOnUiThread { result.error("NATIVE_LIBRARY","Zstandard library unavailable",null) } }
            }
        }
    }
}
